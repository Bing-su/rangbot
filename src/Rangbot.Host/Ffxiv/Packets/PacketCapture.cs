using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;

namespace Rangbot.Host;

/// <summary>Buffers a short local sample of server packets. The host serializes access.</summary>
public sealed class PacketCapture
{
    private const string Signature = "# rangbot packet capture v1";
    private const string Columns = "elapsed_ms\topcode\tpayload_bytes\theader_hex\tpayload_prefix_hex";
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
    private readonly List<string> rows = new();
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
        IReadOnlyDictionary<(ushort Opcode, int Size), FfxivOpcodeProfiles.Layout>? profile = FfxivOpcodeProfiles.ForBuild(build, region);
        if (profile is null || groups.Length == 0)
        {
            return null;
        }
        HashSet<string> requested = new(groups, StringComparer.Ordinal);
        Dictionary<ushort, SampleCount> selected = profile
            .Where(entry => requested.Contains(FfxivOpcodeProfiles.CaptureGroup(entry.Value.Name)))
            .ToDictionary(entry => entry.Key.Opcode, entry =>
                new SampleCount(FfxivOpcodeProfiles.CaptureGroup(entry.Value.Name), entry.Value.Name, entry.Key.Size));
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
            if (sample.Expected is null || payloadSize == sample.Expected)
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
        rows.Add(FormattableString.Invariant($"{nowMs - startMs}\t{opcode}\t{payloadSize}\t{header}\t{prefix}"));
    }

    /// <summary>Writes the frozen sample as TSV, preceded by capture metadata.</summary>
    public void Write(TextWriter writer)
    {
        if (!stopped)
        {
            throw new InvalidOperationException("Stop the packet capture before writing it.");
        }
        writer.WriteLine(Signature);
        writer.WriteLine("# region=" + region);
        writer.WriteLine("# build=" + build.Replace('\r', ' ').Replace('\n', ' '));
        writer.WriteLine("# plugin=" + pluginVersion.ToString());
        writer.WriteLine("# payload_prefix_bytes=" + PrefixSize.ToString(CultureInfo.InvariantCulture));
        string regionSource = regionConfirmed ? "packet" : selection is null ? "operator" : "profile";
        writer.WriteLine("# region_source=" + regionSource);
        writer.WriteLine(Columns);
        foreach (string row in rows)
        {
            writer.WriteLine(row);
        }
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
        if (reader.ReadLine() != Signature)
        {
            throw new InvalidDataException("Invalid capture signature.");
        }
        string region = ReadMetadata(reader, "# region=");
        string build = ReadMetadata(reader, "# build=");
        string plugin = ReadMetadata(reader, "# plugin=");
        string prefixText = ReadMetadata(reader, "# payload_prefix_bytes=");
        if (region is not ("Global" or "CN" or "KR" or "TC") || !Version.TryParse(plugin, out _)
            || !System.Text.RegularExpressions.Regex.IsMatch(build, @"\A[0-9]{4}\.[0-9]{2}\.[0-9]{2}\.[0-9]{4}\.[0-9]{4}\z")
            || !int.TryParse(prefixText, NumberStyles.None, CultureInfo.InvariantCulture, out int prefix)
            || prefix is not (128 or 1080 or PrefixSize))
        {
            throw new InvalidDataException("Invalid capture metadata.");
        }
        string? columns = reader.ReadLine();
        if (columns is "# region_source=packet" or "# region_source=operator" or "# region_source=profile")
        {
            columns = reader.ReadLine();
        }
        if (columns != Columns)
        {
            throw new InvalidDataException("Invalid capture columns.");
        }
        string profileRegion = region switch { "CN" => "Chinese", "KR" => "Korean", _ => region };
        // The replay decoder owns its history and never writes to the live input queue.
        FfxivPacketLogs decoder = new(build, null, profileRegion);
        ReplayEvidence result = new(build, region, decoder.HasProfile);
        string? row;
        while ((row = reader.ReadLine()) is not null)
        {
            ReplayRow(decoder, result, row, prefix);
        }
        return result;
    }

    private static string ReadMetadata(TextReader reader, string key)
    {
        string? row = reader.ReadLine();
        if (row is null || !row.StartsWith(key, StringComparison.Ordinal))
        {
            throw new InvalidDataException("Missing capture metadata.");
        }
        return row.Substring(key.Length);
    }

    private static void ReplayRow(FfxivPacketLogs decoder, ReplayEvidence result, string row, int prefix)
    {
        string[] fields = row.Split('\t');
        if (result.Packets >= PacketLimit || fields.Length != 5
            || !long.TryParse(fields[0], NumberStyles.None, CultureInfo.InvariantCulture, out long elapsed)
            || elapsed < result.ElapsedMs || elapsed > FfxivPacketLogs.MaximumEpochMilliseconds
            || !ushort.TryParse(fields[1], NumberStyles.None, CultureInfo.InvariantCulture, out ushort opcode)
            || !int.TryParse(fields[2], NumberStyles.None, CultureInfo.InvariantCulture, out int payload)
            || payload > int.MaxValue - HeaderSize)
        {
            throw new InvalidDataException("Invalid capture row.");
        }
        int captured = Math.Min(payload, prefix);
        byte[] bytes = new byte[HeaderSize + captured];
        ReadHex(fields[3], bytes, 0, HeaderSize);
        ReadHex(fields[4], bytes, HeaderSize, captured);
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
        if (captured < payload)
        {
            result.Truncated++;
            return;
        }
        if (lengthMismatch)
        {
            return;
        }
        IReadOnlyList<string> lines = decoder.Decode(elapsed, bytes, out string? overlayEvent, out bool rejected);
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
