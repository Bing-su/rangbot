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
    internal readonly struct Layout(int code, int size, int slots, int prefix = 0, string name = "")
    {
        internal int Code { get; } = code;
        internal int Size { get; } = size;
        internal int Slots { get; } = slots;
        internal int Prefix { get; } = prefix;
        internal string Name { get; } = name;
    }

    private static readonly Dictionary<string, Layout> Layouts = new(StringComparer.Ordinal)
    {
        ["MapEffect"] = new(257, 16, 1),
        ["MapEffect4"] = new(257, 24, 4),
        ["MapEffect8"] = new(257, 44, 8),
        ["MapEffect12"] = new(257, 64, 12),
        ["CEDirector"] = new(259, 16, 0),
        ["RSVData"] = new(262, 1080, 0),
        ["ActorCast"] = new(263, 32, 0),
        ["Ability1"] = new(264, 124, 1),
        ["Ability8"] = new(264, 636, 8),
        ["Ability16"] = new(264, 1212, 16),
        ["Ability24"] = new(264, 1788, 24),
        ["Ability32"] = new(264, 2364, 32),
        ["NpcYell"] = new(266, 32, 0),
        ["BattleTalk2"] = new(267, 40, 0),
        ["Countdown"] = new(268, 48, 0),
        ["CountdownCancel"] = new(269, 40, 0),
        ["ActorMove"] = new(270, 16, 0),
        ["ActorSetPos"] = new(271, 24, 0),
        ["NpcSpawn"] = new(272, 624, 0),
        ["ActorControl"] = new(273, 24, 0),
        ["ActorControlSelf"] = new(274, 32, 0),
    };

    private static readonly Lazy<Dictionary<(string Build, string Region), Dictionary<(ushort Opcode, int Size), Layout>>> Bundled = new(() =>
    {
        using Stream stream = typeof(FfxivOpcodeProfiles).Assembly.GetManifestResourceStream("Rangbot.Host.ffxiv-opcodes.toml")
            ?? throw new InvalidDataException("The bundled opcode table is missing.");
        using StreamReader reader = new(stream);
        return Read(reader.ReadToEnd());
    });

    internal static IReadOnlyDictionary<(ushort Opcode, int Size), Layout>? ForBuild(string? build, string? region)
    {
        if (build is null)
        {
            return null;
        }
        if (region is not null)
        {
            return Bundled.Value.TryGetValue((build, region), out Dictionary<(ushort Opcode, int Size), Layout>? profile) ? profile : null;
        }
        // Build-only lookup is safe only when there is exactly one possible region.
        Dictionary<(ushort Opcode, int Size), Layout>[] matches = Bundled.Value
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
        .Distinct(StringComparer.Ordinal).Append("AbilityExtraAoe").ToArray();

    // The pinned OverlayPlugin and Machina tables supply opcodes. Candidate capture does not assume a layout.
    internal static (string Group, string Family, ushort Opcode)[] CaptureCandidates(string? build, string? region) => (build, region) switch
    {
        ("2026.10.16.0000.0000", "Global") =>
        [
            ("NpcSpawn", "NpcSpawn", 0x17D),
        ],
        ("2026.10.06.0000.0000", "Chinese") =>
        [
            ("ActorCast", "ActorCast", 0x301),
            ("AbilityExtraAoe", "Ability8", 0x13F),
            ("AbilityExtraAoe", "Ability16", 0x390),
            ("AbilityExtraAoe", "Ability24", 0x9E),
            ("AbilityExtraAoe", "Ability32", 0x276),
        ],
        ("2026.10.06.0000.0000", "Korean") =>
        [
            ("NpcSpawn", "NpcSpawn", 0x114),
        ],
        ("2026.09.14.0000.0000", "TC") =>
        [
            ("ActorCast", "ActorCast", 0x35D),
            ("NpcSpawn", "NpcSpawn", 0x374),
            ("AbilityExtraAoe", "Ability8", 0x13C),
            ("AbilityExtraAoe", "Ability16", 0x133),
            ("AbilityExtraAoe", "Ability24", 0x7A),
            ("AbilityExtraAoe", "Ability32", 0x1DF),
        ],
        _ => [],
    };

    internal static string? ResolveRegion(string? build, string? region)
    {
        IReadOnlyDictionary<(ushort Opcode, int Size), Layout>? profile = ForBuild(build, region);
        return profile is null ? null : Bundled.Value.First(entry => ReferenceEquals(entry.Value, profile)).Key.Region;
    }

    internal static IEnumerable<string> Families => Layouts.Keys;

    internal static Dictionary<(string Build, string Region), Dictionary<(ushort Opcode, int Size), Layout>> Read(string source)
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
        Dictionary<(string Build, string Region), Dictionary<(ushort Opcode, int Size), Layout>> profiles = new();
        foreach (KeyValuePair<string, object> entry in document)
        {
            string region = entry.Key;
            // The pinned Global and Korean ActorCast structs both declare a packed 16-bit rotation.
            bool hasPackedActorCast = region is "Global" or "Korean";
            bool hasNpcSpawn = region == "Chinese";
            int abilityLayouts = region is "Global" or "Korean" ? 5 : 1;
            int expectedPackets = Layouts.Count - (hasPackedActorCast ? 0 : 1) - (hasNpcSpawn ? 0 : 1)
                - (5 - abilityLayouts);
            if (region is not ("Chinese" or "Global" or "Korean" or "TC") || entry.Value is not TomlTable table || table.Count != 2
                || !table.TryGetValue("build", out object? buildValue) || buildValue is not string build
                || !Regex.IsMatch(build, @"\A[0-9]{4}\.[0-9]{2}\.[0-9]{2}\.[0-9]{4}\.[0-9]{4}\z")
                || !table.TryGetValue("packets", out object? packetsValue) || packetsValue is not TomlTable packets
                || packets.Count != expectedPackets
                || packets.ContainsKey("ActorCast") != hasPackedActorCast
                || packets.ContainsKey("NpcSpawn") != hasNpcSpawn
                || !packets.ContainsKey("MapEffect")
                || !packets.ContainsKey("Ability1")
                || packets.Keys.Count(name => name.StartsWith("Ability", StringComparison.Ordinal)) != abilityLayouts)
            {
                throw new InvalidDataException($"Invalid opcode profile for {region}. Expected an exact build and every supported packet.");
            }
            Dictionary<(ushort Opcode, int Size), Layout> profile = new();
            HashSet<ushort> opcodes = new();
            foreach (KeyValuePair<string, object> packet in packets)
            {
                string name = packet.Key;
                if (!Layouts.TryGetValue(name, out Layout layout) || packet.Value is not TomlTable mapping || mapping.Count != 2
                    || !mapping.TryGetValue("opcode", out object? opcodeValue) || opcodeValue is not long opcode
                    || opcode is < 1 or > ushort.MaxValue
                    || !mapping.TryGetValue("payload_bytes", out object? sizeValue) || sizeValue is not long size)
                {
                    throw new InvalidDataException($"Invalid opcode mapping for {region}.{name}.");
                }
                // Global and Chinese layouts and Korean captures have a 16-byte countdown prefix.
                if (region is "Global" or "Chinese" or "Korean" && layout.Code is 268 or 269)
                {
                    layout = new Layout(layout.Code, layout.Size + 16, layout.Slots, 16);
                }
                if (region == "Chinese" && name == "Ability1")
                {
                    // The 7.57 Chinese single-target effect ends before the four-byte trailing padding.
                    layout = new Layout(layout.Code, 120, layout.Slots);
                }
                if (region == "Korean" && name == "ActorControlSelf")
                {
                    // The captured Korean build adds eight bytes after the existing fields.
                    layout = new Layout(layout.Code, 40, layout.Slots);
                }
                if (size != layout.Size || !opcodes.Add((ushort)opcode))
                {
                    throw new InvalidDataException($"Duplicate opcode or incompatible payload size for {region}.{name}.");
                }
                profile.Add(((ushort)opcode, layout.Size), new Layout(layout.Code, layout.Size, layout.Slots, layout.Prefix, name));
            }
            profiles.Add((build, region), profile);
        }
        return profiles;
    }
}
