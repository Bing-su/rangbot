using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using Tomlyn;
using Tomlyn.Model;

namespace Rangbot.Host;

internal static class FfxivOpcodeProfiles
{
    internal readonly struct Layout(int code, int minimumBytes, int slots, int prefix = 0, string name = "")
    {
        internal int Code { get; } = code;
        internal int MinimumBytes { get; } = minimumBytes;
        internal int Slots { get; } = slots;
        internal int Prefix { get; } = prefix;
        internal string Name { get; } = name;
    }

    private static readonly Dictionary<string, Layout> Layouts = new(StringComparer.Ordinal)
    {
        ["MapEffect"] = new(257, 9, 1),
        ["MapEffect4"] = new(257, 19, 4),
        ["MapEffect8"] = new(257, 35, 8),
        ["MapEffect12"] = new(257, 51, 12),
        ["CEDirector"] = new(259, 16, 0),
        ["RSVData"] = new(262, 52, 0),
        ["ActorCast"] = new(263, 30, 0),
        ["Ability1"] = new(264, 28, 1),
        ["Ability8"] = new(264, 630, 8),
        ["Ability16"] = new(264, 1206, 16),
        ["Ability24"] = new(264, 1782, 24),
        ["Ability32"] = new(264, 2358, 32),
        ["NpcYell"] = new(266, 14, 0),
        ["BattleTalk2"] = new(267, 40, 0),
        ["Countdown"] = new(268, 43, 0),
        ["CountdownCancel"] = new(269, 40, 0),
        ["ActorMove"] = new(270, 12, 0),
        ["ActorSetPos"] = new(271, 20, 0),
        ["NpcSpawn"] = new(272, 150, 0),
        ["ActorControl"] = new(273, 20, 0),
        ["ActorControlSelf"] = new(274, 32, 0),
    };

    private static readonly Lazy<Dictionary<(string Build, string Region), Dictionary<ushort, Layout>>> Bundled = new(() =>
    {
        using Stream stream = typeof(FfxivOpcodeProfiles).Assembly.GetManifestResourceStream("Rangbot.Host.ffxiv-opcodes.toml")
            ?? throw new InvalidDataException("The bundled opcode table is missing.");
        using StreamReader reader = new(stream);
        return Read(reader.ReadToEnd());
    });

    internal static IReadOnlyDictionary<ushort, Layout>? ForBuild(string? build, string? region)
    {
        if (build is null)
        {
            return null;
        }
        if (region is not null)
        {
            return Bundled.Value.TryGetValue((build, region), out Dictionary<ushort, Layout>? profile) ? profile : null;
        }
        // Build-only lookup is safe only when there is exactly one possible region.
        Dictionary<ushort, Layout>[] matches = Bundled.Value
            .Where(entry => entry.Key.Build == build)
            .Select(entry => entry.Value)
            .Take(2)
            .ToArray();
        return matches.Length == 1 ? matches[0] : null;
    }

    internal static bool NeedsRegion(string? build)
        => build is not null && Bundled.Value.Keys.Count(key => key.Build == build) > 1;

    // The layout catalog drives both the inventory and the capture allowlist.
    internal static string CaptureGroup(string layout)
    {
        if (layout == "MapEffect")
        {
            return "MapEffectSingle";
        }
        if (!Layouts.TryGetValue(layout, out Layout definition))
        {
            return layout;
        }
        return definition.Code switch { 257 => "MapEffect", 264 => "AbilityExtra", _ => layout };
    }

    internal static string[] CaptureGroups { get; } = Layouts.Keys.Select(CaptureGroup)
        .Distinct(StringComparer.Ordinal).ToArray();

    // The pinned OverlayPlugin and Machina tables supply opcodes. Candidate capture does not assume a layout.
    internal static (string Group, string Family, ushort Opcode)[] CaptureCandidates(string? build, string? region) => (build, region) switch
    {
        ("2026.10.06.0000.0000", "Chinese") =>
        [
            ("ActorCast", "ActorCast", 0x301),
        ],
        _ => [],
    };

    internal static string? ResolveRegion(string? build, string? region)
    {
        IReadOnlyDictionary<ushort, Layout>? profile = ForBuild(build, region);
        return profile is null ? null : Bundled.Value.First(entry => ReferenceEquals(entry.Value, profile)).Key.Region;
    }

    internal static IEnumerable<string> Families => Layouts.Keys;

    internal static Dictionary<(string Build, string Region), Dictionary<ushort, Layout>> Read(string source)
    {
        const string fileName = "ffxiv-opcodes.toml";
        TomlTable document;
        try
        {
            document = TomlSerializer.Deserialize<TomlTable>(source) ?? throw new InvalidDataException($"Empty {fileName}.");
        }
        catch (TomlException exception)
        {
            throw new InvalidDataException($"Invalid {fileName}.", exception);
        }

        if (document.Count != 4)
        {
            throw new InvalidDataException("The opcode table requires one profile each for Chinese, Global, Korean and TC.");
        }
        Dictionary<(string Build, string Region), Dictionary<ushort, Layout>> profiles = new();
        foreach (KeyValuePair<string, object> entry in document)
        {
            string region = entry.Key;
            // The pinned producer selects the Global packed cast struct for TC; Chinese heading evidence conflicts.
            bool hasPackedActorCast = region is "Global" or "Korean" or "TC";
            int expectedPackets = Layouts.Count - (hasPackedActorCast ? 0 : 1);
            if (region is not ("Chinese" or "Global" or "Korean" or "TC") || entry.Value is not TomlTable table || table.Count != 2
                || !table.TryGetValue("build", out object? buildValue) || buildValue is not string build
                || !Regex.IsMatch(build, @"\A[0-9]{4}\.[0-9]{2}\.[0-9]{2}\.[0-9]{4}\.[0-9]{4}\z")
                || !table.TryGetValue("packets", out object? packetsValue) || packetsValue is not TomlTable packets
                || packets.Count != expectedPackets
                || packets.ContainsKey("ActorCast") != hasPackedActorCast
                || !packets.ContainsKey("NpcSpawn")
                || !packets.ContainsKey("MapEffect")
                || !packets.ContainsKey("Ability1")
                || packets.Keys.Count(name => name.StartsWith("Ability", StringComparison.Ordinal)) != 5)
            {
                throw new InvalidDataException($"Invalid opcode profile for {region}. Expected an exact build and every supported packet.");
            }
            Dictionary<ushort, Layout> profile = new();
            HashSet<ushort> opcodes = new();
            foreach (KeyValuePair<string, object> packet in packets)
            {
                string name = packet.Key;
                if (!Layouts.TryGetValue(name, out Layout layout) || packet.Value is not TomlTable mapping || mapping.Count != 2
                    || !mapping.TryGetValue("opcode", out object? opcodeValue) || opcodeValue is not long opcode
                    || opcode is < 1 or > ushort.MaxValue
                    || !mapping.TryGetValue("minimum_payload_bytes", out object? sizeValue) || sizeValue is not long size)
                {
                    throw new InvalidDataException($"Invalid opcode mapping for {region}.{name}.");
                }
                // Global and Chinese layouts and Korean captures have a 16-byte countdown prefix.
                if (region is "Global" or "Chinese" or "Korean" && layout.Code is 268 or 269)
                {
                    layout = new Layout(layout.Code, layout.MinimumBytes + 16, layout.Slots, 16);
                }
                if (size != layout.MinimumBytes || !opcodes.Add((ushort)opcode))
                {
                    throw new InvalidDataException($"Duplicate opcode or incompatible minimum payload size for {region}.{name}.");
                }
                profile.Add((ushort)opcode, new Layout(layout.Code, layout.MinimumBytes, layout.Slots, layout.Prefix, name));
            }
            profiles.Add((build, region), profile);
        }
        return profiles;
    }
}
