using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;

namespace Rangbot.Host;

/// <summary>Produces numbered observations from build-matched FFXIV server messages.</summary>
public sealed class FfxivPacketLogs(string? build, string? locale, string? region = null)
{
    private const int HeaderSize = 32;
    // Packed actor layouts are announced only when the selected build can decode them.
    private static readonly (int Code, string Name, int Version, bool RequiresLayout)[] RegistrationsByCode =
    [
        (256, "RegisterLogLine", 1, false),
        (257, "MapEffect", 2, false),
        (258, "FateDirector", 1, false),
        (259, "CEDirector", 1, false),
        (260, "InCombat", 1, false),
        (261, "CombatantMemory", 1, false),
        (262, "RSVData", 1, false),
        (263, "ActorCastExtra", 1, true),
        (264, "AbilityExtra", 1, true),
        (265, "ContentFinderSettings", 1, false),
        (266, "NpcYell", 1, false),
        (267, "BattleTalk2", 1, false),
        (268, "Countdown", 1, false),
        (269, "CountdownCancel", 1, false),
        (270, "ActorMove", 1, false),
        (271, "ActorSetPos", 1, false),
        (272, "NpcSpawnExtra", 1, true),
        (273, "ActorControlExtra", 1, false),
        (274, "ActorControlSelfExtra", 1, false),
    ];

    private readonly IReadOnlyDictionary<ushort, FfxivOpcodeProfiles.Layout>? profile = FfxivOpcodeProfiles.ForBuild(build, region);
    private readonly Dictionary<byte, string> criticalEngagements = new();
    private readonly Dictionary<uint, uint> fates = new();
    private string? currentLocale = locale;
    private Dictionary<ushort, PacketEvidence>? evidence;

    internal sealed class PacketEvidence(string family, ushort opcode, int minimumPayloadBytes)
    {
        public string Family { get; } = family;
        public string Group => FfxivOpcodeProfiles.CaptureGroup(Family);
        public ushort Opcode { get; } = opcode;
        public int MinimumPayloadBytes { get; } = minimumPayloadBytes;
        public int? ActualPayloadBytes { get; internal set; }
        public long Received { get; internal set; }
        public long LengthMismatches { get; internal set; }
        public int? LastMismatchBytes { get; internal set; }
        public long NoOutput { get; internal set; }
        public long DecodeRejected { get; internal set; }
        public long Produced { get; internal set; }
        public long Queued { get; internal set; }
        public long QueueRejected { get; internal set; }
        public long? FirstSequence { get; internal set; }
        public long? LastSequence { get; internal set; }
        public long? DecodeLogId { get; internal set; }
    }

    // Only profile opcodes allocate evidence. Unknown traffic never grows the diagnostic inventory.
    private Dictionary<ushort, PacketEvidence> Evidence => evidence ??= profile?.ToDictionary(
        entry => entry.Key,
        entry => new PacketEvidence(entry.Value.Name, entry.Key, entry.Value.MinimumBytes))
        ?? new Dictionary<ushort, PacketEvidence>();

    internal IReadOnlyCollection<PacketEvidence> ReadEvidence() => Evidence.Values;

    internal bool HasLengthMismatch(ushort opcode, int payloadBytes)
        => Evidence.TryGetValue(opcode, out PacketEvidence? entry) && payloadBytes < entry.MinimumPayloadBytes;

    internal IEnumerable<string> UnsupportedFamilies()
        => profile is null
            ? Array.Empty<string>()
            : FfxivOpcodeProfiles.Families.Except(Evidence.Values.Select(entry => entry.Family));

    internal long TerritoryResets { get; private set; }

    internal PacketEvidence? ObservePacket(byte[] packet)
    {
        if (packet is null || packet.Length < HeaderSize || !BitConverter.IsLittleEndian
            || !Evidence.TryGetValue(BitConverter.ToUInt16(packet, 18), out PacketEvidence? entry))
        {
            return null;
        }
        int size = packet.Length - HeaderSize;
        entry.Received++;
        entry.ActualPayloadBytes = size;
        if (size < entry.MinimumPayloadBytes)
        {
            entry.LengthMismatches++;
            entry.LastMismatchBytes = size;
        }
        return entry;
    }

    /// <summary>Indicates whether this decoder matched an exact build profile.</summary>
    public bool HasProfile => profile is not null;

    /// <summary>Updates the RSV locale without discarding territory observations.</summary>
    public void UpdateLocale(string? observedLocale) => currentLocale = observedLocale;

    /// <summary>Discards deduplication history so territory-local keys can be reused.</summary>
    public void ResetTerritory() => ResetTerritory(isTransition: true);

    internal void ResetTerritory(bool isTransition)
    {
        criticalEngagements.Clear();
        fates.Clear();
        if (isTransition)
        {
            TerritoryResets++;
        }
    }

    /// <summary>Announces the numbered packet formats for a supported build.</summary>
    public IReadOnlyList<string> Registrations(DateTime timestamp)
        => Registrations(timestamp, memoryOnly: false);

    internal IReadOnlyList<string> MemoryRegistrations(DateTime timestamp)
        => Registrations(timestamp, memoryOnly: true);

    private string[] Registrations(DateTime timestamp, bool memoryOnly)
    {
        if (profile is null)
        {
            return Array.Empty<string>();
        }
        string time = timestamp.ToString("HH:mm:ss.fff", CultureInfo.InvariantCulture);
        List<string> records = new();
        foreach ((int Code, string Name, int Version, bool RequiresLayout) registration in RegistrationsByCode)
        {
            bool memory = registration.Code is 260 or 261 or 265;
            if (memory != memoryOnly)
            {
                continue;
            }
            // Actor memory has a Global candidate only; registration must not imply a regional reader exists.
            if (registration.Code == 261 && FfxivOpcodeProfiles.ResolveRegion(build, region) != "Global")
            {
                continue;
            }
            if (!registration.RequiresLayout || profile.Values.Any(layout => layout.Code == registration.Code))
            {
                string payload = FormattableString.Invariant($"{registration.Code}:rangbot:{registration.Name}:{registration.Version}");
                records.Add(Format(time, 256, payload));
            }
        }
        return records.ToArray();
    }

    /// <summary>Returns ordered numbered records for a build-matched packet with enough readable fields.</summary>
    public IReadOnlyList<string> Decode(long epochMilliseconds, byte[] packet)
        => Decode(epochMilliseconds, packet, out _);

    /// <summary>Returns numbered records and any non-log event from the same packet.</summary>
    public IReadOnlyList<string> Decode(long epochMilliseconds, byte[] packet, out string? overlayEvent)
        => Decode(epochMilliseconds, packet, out overlayEvent, out _);

    internal const long MaximumEpochMilliseconds = 253402300799999L;

    internal static bool HasValidFrame(long epochMilliseconds, byte[] packet)
        => packet is not null && packet.Length >= HeaderSize && BitConverter.IsLittleEndian
            && BitConverter.ToUInt32(packet, 0) == packet.Length
            && epochMilliseconds is >= 0 and <= MaximumEpochMilliseconds;

    /// <summary>Returns decoded output and identifies malformed frames or payloads.</summary>
    /// <remarks>A rejected packet produces neither records nor an overlay event.</remarks>
    public IReadOnlyList<string> Decode(long epochMilliseconds, byte[] packet, out string? overlayEvent, out bool rejected)
    {
        overlayEvent = null;
        rejected = false;
        if (!HasValidFrame(epochMilliseconds, packet))
        {
            rejected = true;
            return Array.Empty<string>();
        }
        return DecodePayload(epochMilliseconds, packet, out overlayEvent, out rejected);
    }

    /// <summary>Decodes a captured prefix without inventing bytes for an omitted, unused tail.</summary>
    public IReadOnlyList<string> DecodeCaptured(long epochMilliseconds, byte[] packet, out string? overlayEvent, out bool rejected)
    {
        overlayEvent = null;
        rejected = packet is null || packet.Length < HeaderSize || !BitConverter.IsLittleEndian
            || BitConverter.ToUInt32(packet, 0) < packet.Length
            || epochMilliseconds is < 0 or > MaximumEpochMilliseconds;
        return rejected ? Array.Empty<string>() : DecodePayload(epochMilliseconds, packet!, out overlayEvent, out rejected);
    }

    private string[] DecodePayload(long epochMilliseconds, byte[] packet, out string? overlayEvent, out bool rejected)
    {
        overlayEvent = null;
        rejected = false;
        ushort opcode = BitConverter.ToUInt16(packet, 18);
        if (profile is null || !profile.TryGetValue(opcode, out FfxivOpcodeProfiles.Layout layout))
        {
            return Array.Empty<string>();
        }
        if (packet.Length - HeaderSize < layout.MinimumBytes)
        {
            rejected = true;
            return Array.Empty<string>();
        }

        if (layout.Code == 273 && Word(packet, 0) == 0x01F8)
        {
            // StatusUpdate shares the ActorControl layout but is outside the numbered line 273 categories.
            overlayEvent = OnlineStatus(packet);
            return Array.Empty<string>();
        }
        DateTimeOffset timestamp = DateTimeOffset.FromUnixTimeMilliseconds(epochMilliseconds).ToLocalTime();
        if (layout.Code == 262)
        {
            string? rsv = DecodeRsvRecord(packet, timestamp);
            rejected = rsv is null;
            return rsv is null ? Array.Empty<string>() : [rsv];
        }
        string time = timestamp.ToString("HH:mm:ss.fff", CultureInfo.InvariantCulture);
        if (layout.Code == 257)
        {
            return MapEffects(packet, layout.Slots, time, out rejected);
        }
        if (layout.Code == 274 && Word(packet, 0) is 0x0942 or 0x0935 or 0x093C)
        {
            string? fate = FateDirector(packet);
            return fate is null ? Array.Empty<string>() : [Format(time, 258, fate)];
        }
        string? payload = layout.Code switch
        {
            259 => CriticalEngagement(packet),
            263 => ActorCastExtra(packet),
            264 => AbilityExtra(packet, layout.Slots),
            266 => NpcYell(packet),
            267 => BattleTalk(packet),
            268 => Countdown(packet, layout.Prefix),
            269 => CountdownCancel(packet, layout.Prefix),
            270 => ActorMove(packet),
            271 => ActorSetPosition(packet),
            272 => NpcSpawnExtra(packet),
            273 => ActorControlExtra(packet),
            274 => ActorControlSelfExtra(packet),
            _ => null,
        };
        // Position records only return null when payload validation fails.
        rejected = payload is null && layout.Code == 271;
        return payload is null ? Array.Empty<string>() : [Format(time, layout.Code, payload)];
    }

    private static string Format(string time, int code, string payload)
        => FormattableString.Invariant($"[{time}] {code} {code:X}:{payload}");

    private static string OnlineStatus(byte[] packet)
    {
        uint target = BitConverter.ToUInt32(packet, 4);
        uint rawStatus = Dword(packet, 4);
        string status = rawStatus switch
        {
            0 => "Online",
            12 => "Busy",
            15 => "InCutscene",
            17 => "AFK",
            21 => "LookingToMeld",
            22 => "RP",
            23 => "LookingForParty",
            _ => "Unknown",
        };
        // Only fixed labels and unsigned numbers enter the JSON.
        return FormattableString.Invariant($"{{\"type\":\"OnlineStatusChanged\",\"target\":{target},\"rawStatus\":{rawStatus},\"status\":\"{status}\"}}");
    }

    private static string? ActorControlExtra(byte[] packet)
    {
        ushort category = Word(packet, 0);
        // Only the pinned extension categories belong to line 273. Other ActorControl categories have their own semantics.
        if (category is not (0x0031 or 0x003E or 0x003F or 0x00B8 or 0x0197 or 0x019D or 0x0834))
        {
            return null;
        }
        uint actor = BitConverter.ToUInt32(packet, 4);
        return FormattableString.Invariant($"{actor:X8}:{category:X4}:{Dword(packet, 4):X}:{Dword(packet, 8):X}:{Dword(packet, 12):X}:{Dword(packet, 16):X}");
    }

    private static string? ActorControlSelfExtra(byte[] packet)
    {
        ushort category = Word(packet, 0);
        // Line 274 preserves the two game log-message categories and their raw parameters.
        if (category is not (0x020F or 0x0210))
        {
            return null;
        }
        uint actor = BitConverter.ToUInt32(packet, 4);
        return FormattableString.Invariant($"{actor:X8}:{category:X4}:{Dword(packet, 4):X}:{Dword(packet, 8):X}:{Dword(packet, 12):X}:{Dword(packet, 16):X}:{Dword(packet, 20):X}:{Dword(packet, 24):X}");
    }

    private string? FateDirector(byte[] packet)
    {
        uint fateId = Dword(packet, 4);
        uint progress = Dword(packet, 8);
        string category;
        switch (Word(packet, 0))
        {
            case 0x0942:
                if (fates.ContainsKey(fateId))
                {
                    return null;
                }
                fates.Add(fateId, 0);
                category = "Add";
                break;
            case 0x0935:
                if (!fates.Remove(fateId))
                {
                    return null;
                }
                category = "Remove";
                break;
            default:
                if (fates.TryGetValue(fateId, out uint previous) && previous == progress)
                {
                    return null;
                }
                fates[fateId] = progress;
                category = "Update";
                break;
        }
        return FormattableString.Invariant($"{category}:{Word(packet, 2):X4}:{fateId:X8}:{progress:X8}:{Dword(packet, 12):X8}:{Dword(packet, 16):X8}:{Dword(packet, 20):X8}:{Dword(packet, 24):X8}:{Dword(packet, 28):X8}");
    }

    private static string ReadText(byte[] packet, int payloadOffset, int length)
    {
        int start = HeaderSize + payloadOffset;
        int end = Array.IndexOf(packet, (byte)0, start, length);
        return Encoding.UTF8.GetString(packet, start, end < 0 ? length : end - start);
    }

    private static string EscapeLineBreaks(string text) => text.Replace("\r", "\\r").Replace("\n", "\\n");

    private string? DecodeRsvRecord(byte[] packet, DateTimeOffset timestamp)
    {
        uint byteCount = Dword(packet, 0);
        // Never silently shorten a declared value or read beyond a captured prefix.
        if (byteCount > 1028 || byteCount > packet.Length - HeaderSize - 52)
        {
            return null;
        }
        string key = EscapeLineBreaks(ReadText(packet, 4, 48));
        string value = EscapeLineBreaks(ReadText(packet, 52, (int)byteCount));
#pragma warning disable CA1847 // The ACT host also targets .NET Framework 4.8.
        if (key.Contains(":"))
        {
            // The display delimiter is ambiguous in a key. Use the network form with the unavailable checksum marker.
            return key.Contains("|") ? null : FormattableString.Invariant($"262|{timestamp:O}|{currentLocale}|{byteCount:X8}|{key}|{value}|0");
        }
#pragma warning restore CA1847
        string time = timestamp.ToString("HH:mm:ss.fff", CultureInfo.InvariantCulture);
        return Format(time, 262, FormattableString.Invariant($"{currentLocale}:{byteCount:X8}:{key}:{value}"));
    }

    private static string Countdown(byte[] packet, int offset)
    {
        string name = EscapeLineBreaks(ReadText(packet, offset + 11, 32));
        return FormattableString.Invariant($"{Dword(packet, offset):X8}:{Word(packet, offset + 4):X4}:{Word(packet, offset + 6)}:{packet[HeaderSize + offset + 8]:X2}:{name}");
    }

    private static string CountdownCancel(byte[] packet, int offset)
    {
        string name = EscapeLineBreaks(ReadText(packet, offset + 8, 32));
        return FormattableString.Invariant($"{Dword(packet, offset):X8}:{Word(packet, offset + 4):X4}:{name}");
    }

    private static string[] MapEffects(byte[] packet, int slots, string time, out bool rejected)
    {
        if (slots == 1)
        {
            rejected = false;
            uint instance = Dword(packet, 0);
            string instanceId = instance == 0 ? string.Empty : instance.ToString("X8", CultureInfo.InvariantCulture);
            return [Format(time, 257, FormattableString.Invariant($"{instanceId}:{Word(packet, 6):X4}{Word(packet, 4):X4}:{packet[HeaderSize + 8]:X2}::"))];
        }
        int count = Word(packet, 0);
        // The producer treats an empty batch as malformed, not a filtered event.
        rejected = count < 1 || count > slots || 2 + slots * 4 + count > packet.Length - HeaderSize;
        if (rejected)
        {
            return Array.Empty<string>();
        }
        // The batch contains parallel low-flag, high-flag and location arrays.
        string[] records = new string[count];
        for (int index = 0; index < count; index++)
        {
            ushort low = Word(packet, 2 + index * 2);
            ushort high = Word(packet, 2 + (slots + index) * 2);
            byte location = packet[HeaderSize + 2 + slots * 4 + index];
            records[index] = Format(time, 257, FormattableString.Invariant($":{high:X4}{low:X4}:{location:X2}::"));
        }
        return records;
    }

    private string? CriticalEngagement(byte[] packet)
    {
        byte key = packet[HeaderSize + 8];
        byte status = packet[HeaderSize + 10];
        string fields = FormattableString.Invariant($"{Dword(packet, 0):X8}:{Word(packet, 4):X4}:{Word(packet, 6):X4}");
        for (int offset = 8; offset < 16; offset++)
        {
            fields += ":" + packet[HeaderSize + offset].ToString("X2", CultureInfo.InvariantCulture);
        }
        if (status == 0)
        {
            return criticalEngagements.Remove(key) ? fields : null;
        }
        if (criticalEngagements.TryGetValue(key, out string? previous) && previous == fields)
        {
            return null;
        }
        criticalEngagements[key] = fields;
        return fields;
    }

    private static ushort Word(byte[] packet, int offset) => BitConverter.ToUInt16(packet, HeaderSize + offset);
    private static uint Dword(byte[] packet, int offset) => BitConverter.ToUInt32(packet, HeaderSize + offset);
    private static float Float(byte[] packet, int offset) => BitConverter.ToSingle(packet, HeaderSize + offset);
    private static float Coordinate(ushort value) => (float)(value * 3.0518043 * 0.0099999998 - 1000.0);
    private static double Heading(ushort value) => value * 0.009587526 * 0.0099999998 - Math.PI;

    private static string NpcYell(byte[] packet)
        => FormattableString.Invariant($"{Dword(packet, 0):X8}:{Word(packet, 8):X4}:{Word(packet, 12):X4}");

    private static string NpcSpawnExtra(byte[] packet)
    {
        // Spawn identity is in the IPC header. The extension fields are offsets into the payload.
        uint actor = BitConverter.ToUInt32(packet, 4);
        return FormattableString.Invariant($"{actor:X8}:{Dword(packet, 0x58):X8}:{Word(packet, 0x7C):X4}:{packet[HeaderSize + 0x95]:X2}");
    }

    private static string BattleTalk(byte[] packet)
        => FormattableString.Invariant($"{Dword(packet, 0):X8}:{Dword(packet, 8):X8}:{Dword(packet, 12):X4}:{Dword(packet, 16):X4}:{Dword(packet, 20)}:{Dword(packet, 24):X}:{Dword(packet, 28):X}:{Dword(packet, 32):X}:{Dword(packet, 36):X}");

    private static string? ActorMove(byte[] packet)
    {
        uint actor = BitConverter.ToUInt32(packet, 4);
        if (actor < 0x40000000)
        {
            return null;
        }
        // ACT logs use X, Z, Y ordering for the game coordinates.
        return FormattableString.Invariant($"{actor:X8}:{Heading(Word(packet, 0)):F4}:{Word(packet, 2):X4}:{Word(packet, 4):X4}:{Coordinate(Word(packet, 6)):F4}:{Coordinate(Word(packet, 10)):F4}:{Coordinate(Word(packet, 8)):F4}");
    }

    private static string ActorCastExtra(byte[] packet)
    {
        uint actor = BitConverter.ToUInt32(packet, 4);
        // The packed cast uses the same coordinate and heading units as actor movement.
        return FormattableString.Invariant($"{actor:X8}:{Word(packet, 0):X4}:{Coordinate(Word(packet, 24)):F3}:{Coordinate(Word(packet, 28)):F3}:{Coordinate(Word(packet, 26)):F3}:{Heading(Word(packet, 16)):F3}");
    }

    private static string AbilityExtra(byte[] packet, int slots)
    {
        uint actor = BitConverter.ToUInt32(packet, 4);
        string identity = FormattableString.Invariant($"{actor:X8}:{Dword(packet, 8):X4}:{Dword(packet, 12):X8}");
        string animation = FormattableString.Invariant($"{Heading(Word(packet, 26)):F3}:{Dword(packet, 0):X8}");
        if (slots == 1)
        {
            return $"{identity}:0::::{animation}";
        }
        // The position follows a 48-byte header and 72 bytes of effect and target storage per slot.
        int position = 48 + slots * 72;
        return FormattableString.Invariant($"{identity}:1:{Coordinate(Word(packet, position)):F3}:{Coordinate(Word(packet, position + 4)):F3}:{Coordinate(Word(packet, position + 2)):F3}:{animation}");
    }

    private static string? ActorSetPosition(byte[] packet)
    {
        uint actor = BitConverter.ToUInt32(packet, 4);
        float x = Float(packet, 8);
        float y = Float(packet, 16);
        float z = Float(packet, 12);
        if (float.IsNaN(x) || float.IsInfinity(x) || float.IsNaN(y) || float.IsInfinity(y)
            || float.IsNaN(z) || float.IsInfinity(z))
        {
            return null;
        }
        return FormattableString.Invariant($"{actor:X8}:{Heading(Word(packet, 0)):F4}:{packet[HeaderSize + 2]:X2}:{packet[HeaderSize + 3]:X2}:{x:F4}:{y:F4}:{z:F4}");
    }
}
