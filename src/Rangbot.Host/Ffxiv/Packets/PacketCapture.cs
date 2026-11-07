using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Rangbot.Host;

/// <summary>Buffers a short local sample of server packets. The host serializes access.</summary>
public sealed class PacketCapture
{
    internal static bool MatchesRegion(string selected, string? reported)
        => reported is null || reported == (selected switch
        {
            "CN" => "Chinese",
            "KR" => "Korean",
            _ => selected,
        });

    private const int HeaderSize = 32;
    // Keep the full payload of every supported packet, including the 2,364-byte 32-slot action effect.
    internal const int PrefixSize = 2364;
    private const int PacketLimit = 2048;
    private readonly List<CapturedPacket> rows = new();
    private readonly long startMs;
    private readonly string region;
    private readonly string build;
    private readonly Version pluginVersion;
    private readonly bool regionConfirmed;
    private bool stopped;

    private const int MatchingLimit = 64;
    private const int MismatchLimit = 16;
    private Dictionary<ushort, SampleCount>? selection;

    internal sealed class SampleCount(string group, string family, int? expected)
    {
        public string Family { get; } = family;
        internal string Group { get; } = group;
        internal int? Expected { get; } = expected;
        public bool CaptureOnly => Expected is null;
        public int Matching { get; internal set; }
        public int Mismatched { get; internal set; }
    }

    internal IEnumerable<SampleCount> Samples => selection?.Values.AsEnumerable() ?? Enumerable.Empty<SampleCount>();

    internal static PacketCapture? StartSelected(string build, string region, Version pluginVersion, long startMs,
        bool regionConfirmed, string[] groups)
    {
        IReadOnlyDictionary<ushort, FfxivOpcodeProfiles.Layout>? profile = FfxivOpcodeProfiles.ForBuild(build, region);
        if (profile is null || groups.Length == 0)
        {
            return null;
        }
        HashSet<string> requested = new(groups, StringComparer.Ordinal);
        Dictionary<ushort, SampleCount> selected = profile
            .Where(entry => requested.Contains(FfxivOpcodeProfiles.CaptureGroup(entry.Value.Name)))
            .ToDictionary(entry => entry.Key, entry =>
                new SampleCount(FfxivOpcodeProfiles.CaptureGroup(entry.Value.Name), entry.Value.Name, entry.Value.MinimumBytes));
        foreach ((string group, string family, ushort opcode) in FfxivOpcodeProfiles.CaptureCandidates(build, region))
        {
            if (requested.Contains(group) && !selected.ContainsKey(opcode))
            {
                selected.Add(opcode, new SampleCount(group, family, null));
            }
        }
        if (!requested.SetEquals(selected.Values.Select(sample => sample.Group)))
        {
            return null;
        }
        string label = region switch { "Chinese" => "CN", "Korean" => "KR", _ => region };
        return new PacketCapture(label, build, pluginVersion, startMs, regionConfirmed) { selection = selected };
    }

    /// <summary>Starts an empty capture associated with one observed game build.</summary>
    public PacketCapture(string region, string build, Version pluginVersion, long startMs, bool regionConfirmed = false)
    {
        this.region = region;
        this.build = build;
        this.pluginVersion = pluginVersion;
        this.startMs = startMs;
        this.regionConfirmed = regionConfirmed;
    }

    /// <summary>Returns whether more packets can be recorded in this sample.</summary>
    public bool IsRecording() => !stopped && rows.Count < PacketLimit;

    internal void ObserveSource(string? observedBuild, string? reportedRegion)
    {
        if (observedBuild != build || !MatchesRegion(region, reportedRegion)
            || (regionConfirmed && reportedRegion is null))
        {
            // Keep the sample available for saving without appending another source's packets.
            Stop();
        }
    }

    /// <summary>Freezes the sample before saving or when the game process changes.</summary>
    public void Stop() => stopped = true;

    /// <summary>Copies a bounded prefix while the callback still owns the packet bytes.</summary>
    public void Add(long nowMs, byte[] packet)
    {
        if (!IsRecording() || packet is null || packet.Length < HeaderSize || !BitConverter.IsLittleEndian
            || BitConverter.ToUInt32(packet, 0) != packet.Length)
        {
            return;
        }
        int payloadSize = packet.Length - HeaderSize;
        ushort opcode = BitConverter.ToUInt16(packet, 18);
        if (selection is not null)
        {
            if (!selection.TryGetValue(opcode, out SampleCount? sample))
            {
                return;
            }
            // Reserve a separate budget for layout changes and for each opcode variant.
            if (sample.Expected is null || payloadSize >= sample.Expected)
            {
                if (sample.Matching >= MatchingLimit)
                {
                    return;
                }
                sample.Matching++;
            }
            else
            {
                if (sample.Mismatched >= MismatchLimit)
                {
                    return;
                }
                sample.Mismatched++;
            }
        }
        string header = BitConverter.ToString(packet, 0, HeaderSize);
        string prefix = payloadSize == 0 ? string.Empty : BitConverter.ToString(packet, HeaderSize, Math.Min(payloadSize, PrefixSize));
        rows.Add(new CapturedPacket
        {
            ElapsedMs = nowMs - startMs,
            Opcode = opcode,
            PayloadBytes = payloadSize,
            HeaderHex = header,
            PayloadPrefixHex = prefix
        });
    }

    /// <summary>Writes the frozen sample as one versioned JSON document.</summary>
    public void Write(TextWriter writer)
    {
        if (!stopped)
        {
            throw new InvalidOperationException("Stop the packet capture before writing it.");
        }
        string regionSource = regionConfirmed ? "packet" : selection is null ? "operator" : "profile";
        CaptureDocument document = new()
        {
            FormatVersion = 1,
            Kind = "packet_capture",
            PayloadPrefixBytes = PrefixSize,
            Source = new CaptureSource
            {
                Region = region switch { "CN" => "Chinese", "KR" => "Korean", _ => region },
                Build = build,
                PluginVersion = pluginVersion.ToString(),
                RegionSource = regionSource
            },
            Packets = rows.ToArray(),
        };
        writer.WriteLine(JsonSerializer.Serialize(document));
    }

    [JsonUnmappedMemberHandling(JsonUnmappedMemberHandling.Disallow)]
    private sealed class CaptureDocument
    {
        [JsonPropertyName("format_version"), JsonRequired] public int FormatVersion { get; set; }
        [JsonPropertyName("kind"), JsonRequired] public string Kind { get; set; } = string.Empty;
        [JsonPropertyName("source"), JsonRequired] public CaptureSource Source { get; set; } = new();
        [JsonPropertyName("payload_prefix_bytes"), JsonRequired] public int PayloadPrefixBytes { get; set; }
        [JsonPropertyName("packets"), JsonRequired] public CapturedPacket[] Packets { get; set; } = Array.Empty<CapturedPacket>();
    }

    [JsonUnmappedMemberHandling(JsonUnmappedMemberHandling.Disallow)]
    private sealed class CaptureSource
    {
        [JsonPropertyName("region"), JsonRequired] public string Region { get; set; } = string.Empty;
        [JsonPropertyName("build"), JsonRequired] public string Build { get; set; } = string.Empty;
        [JsonPropertyName("plugin_version"), JsonRequired] public string PluginVersion { get; set; } = string.Empty;
        [JsonPropertyName("region_source"), JsonRequired] public string RegionSource { get; set; } = string.Empty;
    }

    [JsonUnmappedMemberHandling(JsonUnmappedMemberHandling.Disallow)]
    private sealed class CapturedPacket
    {
        [JsonPropertyName("elapsed_ms"), JsonRequired] public long ElapsedMs { get; set; }
        [JsonPropertyName("opcode"), JsonRequired] public ushort Opcode { get; set; }
        [JsonPropertyName("payload_bytes"), JsonRequired] public int PayloadBytes { get; set; }
        [JsonPropertyName("header_hex"), JsonRequired] public string HeaderHex { get; set; } = string.Empty;
        [JsonPropertyName("payload_prefix_hex"), JsonRequired] public string PayloadPrefixHex { get; set; } = string.Empty;
    }

    internal sealed class ReplayEvidence(string build, string region, bool profileMatched)
    {
        public string Build { get; } = build;
        public string Region { get; } = region;
        public bool ProfileMatched { get; } = profileMatched;
        public int Packets { get; internal set; }
        public int Produced { get; internal set; }
        public int Rejected { get; internal set; }
        public int Truncated { get; internal set; }
        public long ElapsedMs { get; internal set; }
    }

    internal static ReplayEvidence Replay(TextReader reader)
    {
        CaptureDocument document;
        try
        {
            document = JsonSerializer.Deserialize<CaptureDocument>(reader.ReadToEnd())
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
            || !Version.TryParse(source.PluginVersion, out _)
            || source.Build is null || !System.Text.RegularExpressions.Regex.IsMatch(source.Build, @"\A[0-9]{4}\.[0-9]{2}\.[0-9]{2}\.[0-9]{4}\.[0-9]{4}\z")
            || prefix is not (128 or 1080 or PrefixSize) || document.Packets is null || document.Packets.Length > PacketLimit)
        {
            throw new InvalidDataException("Invalid capture metadata.");
        }
        // The replay decoder owns its history and never writes to the live input queue.
        FfxivPacketLogs decoder = new(source.Build, null, source.Region);
        ReplayEvidence result = new(source.Build, source.Region, decoder.HasProfile);
        foreach (CapturedPacket? packet in document.Packets)
        {
            ReplayPacket(decoder, result, packet, prefix);
        }
        return result;
    }

    private static void ReplayPacket(FfxivPacketLogs decoder, ReplayEvidence result, CapturedPacket? packet, int prefix)
    {
        if (packet is null || packet.ElapsedMs < result.ElapsedMs || packet.ElapsedMs > FfxivPacketLogs.MaximumEpochMilliseconds
            || packet.PayloadBytes < 0 || packet.PayloadBytes > int.MaxValue - HeaderSize
            || packet.HeaderHex is null || packet.PayloadPrefixHex is null)
        {
            throw new InvalidDataException("Invalid captured packet.");
        }
        long elapsed = packet.ElapsedMs;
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
        result.ElapsedMs = elapsed;
        bool lengthMismatch = decoder.HasLengthMismatch(opcode, payload);
        if (lengthMismatch)
        {
            result.Rejected++;
        }
        FfxivPacketLogs.PacketEvidence? layout = decoder.ReadEvidence().FirstOrDefault(entry => entry.Opcode == opcode);
        if (captured < payload && (layout is null || captured < layout.MinimumPayloadBytes))
        {
            result.Truncated++;
            return;
        }
        if (lengthMismatch)
        {
            return;
        }
        IReadOnlyList<string> lines = decoder.DecodeCaptured(elapsed, bytes, out string? overlayEvent, out bool rejected);
        result.Produced += lines.Count + (overlayEvent is null ? 0 : 1);
        if (rejected)
        {
            result.Rejected++;
        }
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
#pragma warning disable CA1846 // The ACT host shares this reader on .NET Framework 4.8.
            if (!byte.TryParse(text.Substring(start, 2), NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture, out bytes[offset + index])
#pragma warning restore CA1846
                || (index + 1 < count && text[start + 2] != '-'))
            {
                throw new InvalidDataException("Invalid capture hex.");
            }
        }
    }
}
