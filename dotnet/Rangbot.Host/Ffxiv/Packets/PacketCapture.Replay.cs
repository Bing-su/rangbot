using System;
using System.Collections.Generic;
using System.IO;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Rangbot.Host;

public sealed partial class PacketCapture
{
    private static readonly JsonSerializerOptions ReplayJson = new()
    {
        Converters =
        {
            new CaptureIntegerConverter<int>(int.MaxValue, value => (int)value),
            new CaptureIntegerConverter<ushort>(ushort.MaxValue, value => (ushort)value),
            new CaptureIntegerConverter<long>(FfxivPacketLogs.MaximumEpochMilliseconds, value => value),
        },
    };

    // The offline reader uses JSON numbers: 5, 5.0 and 5e0 denote the same integer.
    private sealed class CaptureIntegerConverter<T>(long maximum, Func<long, T> convert) : JsonConverter<T> where T : struct
    {
        public override T Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
        {
            if (reader.TokenType != JsonTokenType.Number || !reader.TryGetDouble(out double value)
                || value < 0 || value > maximum || value != Math.Truncate(value))
            {
                throw new JsonException("Expected a nonnegative integer in range.");
            }
            return convert((long)value);
        }

        public override void Write(Utf8JsonWriter writer, T value, JsonSerializerOptions options)
            => throw new NotSupportedException();
    }

    internal sealed class ReplayEvidence(string build, string region, string regionSource, bool profileMatched)
    {
        public string Build { get; } = build;
        public string Region { get; } = region;
        public bool ProfileMatched { get; } = profileMatched;
        public string RegionSource { get; } = regionSource;
        public int Packets { get; internal set; }
        public int Produced { get; internal set; }
        public int EmittingPackets { get; internal set; }
        public int UnknownOpcode { get; internal set; }
        public int LengthMismatch { get; internal set; }
        public int NoOutput { get; internal set; }
        public int Rejected { get; internal set; }
        public int Truncated { get; internal set; }
        public long ElapsedMs { get; internal set; }
        internal SortedDictionary<ushort, int> SilentOpcodes { get; } = new();
        internal SortedDictionary<ushort, int> RejectedOpcodes { get; } = new();
    }

    internal static ReplayEvidence Replay(TextReader reader, string? locale = null, long originMs = 0,
        long maximumElapsedMs = FfxivPacketLogs.MaximumEpochMilliseconds, List<string>? records = null)
    {
        CaptureDocument document;
        try
        {
            string json = reader.ReadToEnd();
            if (json.Length > 0 && json[0] == '\uFEFF')
            {
                json = json.Substring(1);
            }
            document = JsonSerializer.Deserialize<CaptureDocument>(json, ReplayJson)
                ?? throw new InvalidDataException("Missing capture document.");
        }
        catch (JsonException error)
        {
            throw new InvalidDataException("Invalid capture JSON.", error);
        }
        CaptureSource? source = document.Source;
        int prefix = document.PayloadPrefixBytes;
        if (document.FormatVersion != 1 || document.Kind != "packet_capture" || source is null
            || source.Region is not ("Global" or "Chinese" or "Korean" or "TC")
            || source.RegionSource is not ("packet" or "operator" or "profile")
            || source.PluginVersion is null
            || !System.Text.RegularExpressions.Regex.IsMatch(source.PluginVersion, @"\A[0-9]+(?:\.[0-9]+){1,3}\z")
            || !Version.TryParse(source.PluginVersion, out _)
            || source.Build is null || !System.Text.RegularExpressions.Regex.IsMatch(source.Build, @"\A[0-9]{4}\.[0-9]{2}\.[0-9]{2}\.[0-9]{4}\.[0-9]{4}\z")
            || prefix is not (128 or 1080 or PrefixSize) || document.Packets is null || document.Packets.Length > PacketLimit)
        {
            throw new InvalidDataException("Invalid capture metadata.");
        }
        // The replay decoder owns its history and never writes to the live input queue.
        FfxivPacketLogs decoder = new(source.Build, locale, source.Region);
        ReplayEvidence result = new(source.Build, source.Region, source.RegionSource, decoder.HasProfile);
        foreach (CapturedPacket? packet in document.Packets)
        {
            if (packet is null || packet.ElapsedMs < result.ElapsedMs)
            {
                throw new InvalidDataException("Invalid captured packet or regressing elapsed time.");
            }
            if (packet.ElapsedMs > maximumElapsedMs)
            {
                throw new InvalidDataException("Capture elapsed time is outside the replay clock range.");
            }
            ReplayPacket(decoder, result, packet, prefix, originMs, records);
        }
        return result;
    }

    private static void ReplayPacket(FfxivPacketLogs decoder, ReplayEvidence result, CapturedPacket packet, int prefix,
        long originMs, List<string>? records)
    {
        if (packet.PayloadBytes < 0 || packet.PayloadBytes > int.MaxValue - HeaderSize
            || packet.HeaderHex is null || packet.PayloadPrefixHex is null)
        {
            throw new InvalidDataException("Invalid captured packet.");
        }
        ushort opcode = packet.Opcode;
        int payload = packet.PayloadBytes;
        int captured = Math.Min(payload, prefix);
        byte[] bytes = new byte[HeaderSize + captured];
        ReadHex(packet.HeaderHex, bytes, 0, HeaderSize);
        ReadHex(packet.PayloadPrefixHex, bytes, HeaderSize, captured);
        if (!BitConverter.IsLittleEndian || BitConverter.ToUInt32(bytes, 0) != payload + HeaderSize
            || BitConverter.ToUInt16(bytes, 18) != opcode)
        {
            throw new InvalidDataException("Inconsistent capture header.");
        }
        result.Packets++;
        result.ElapsedMs = packet.ElapsedMs;
        if (decoder.MinimumPayloadBytes(opcode) is not int minimum)
        {
            result.UnknownOpcode++;
            return;
        }
        if (payload < minimum)
        {
            result.LengthMismatch++;
            return;
        }
        if (captured < minimum)
        {
            result.Truncated++;
            return;
        }
        IReadOnlyList<string> lines = decoder.DecodeCaptured(originMs + packet.ElapsedMs, bytes, out string? overlayEvent, out bool rejected);
        if (rejected)
        {
            result.Rejected++;
            CountOpcode(result.RejectedOpcodes, opcode);
            return;
        }
        if (overlayEvent is null && lines.Count == 0)
        {
            result.NoOutput++;
            CountOpcode(result.SilentOpcodes, opcode);
            return;
        }
        result.EmittingPackets++;
        result.Produced += lines.Count + (overlayEvent is null ? 0 : 1);
        if (overlayEvent is not null)
        {
            records?.Add(overlayEvent);
        }
        records?.AddRange(lines);
    }

    private static void CountOpcode(SortedDictionary<ushort, int> counts, ushort opcode)
    {
        counts.TryGetValue(opcode, out int count);
        counts[opcode] = count + 1;
    }

    private static void ReadHex(string text, byte[] bytes, int offset, int count)
    {
        if (text.Length != Math.Max(0, 3 * count - 1))
        {
            throw new InvalidDataException("Invalid capture hex length.");
        }
        for (int index = 0; index < count; index++)
        {
            int start = 3 * index;
            char high = text[start];
            char low = text[start + 1];
            if (!Uri.IsHexDigit(high) || !Uri.IsHexDigit(low)
                || (index + 1 < count && text[start + 2] != '-'))
            {
                throw new InvalidDataException("Invalid capture hex.");
            }
            bytes[offset + index] = (byte)((Uri.FromHex(high) << 4) | Uri.FromHex(low));
        }
    }
}
