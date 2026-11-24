using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Rangbot.Host;

/// <summary>Buffers a short local sample of server packets. The host serializes access.</summary>
public sealed partial class PacketCapture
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
}
