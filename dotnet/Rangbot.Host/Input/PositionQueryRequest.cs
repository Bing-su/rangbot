using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace Rangbot.Host;

/// <summary>A bounded request for positions or distance from the current source.</summary>
public sealed class PositionQueryRequest
{
    private const int MaximumActors = FfxivMemoryLayout.CombatantTableSize / sizeof(ulong);

    private PositionQueryRequest(string sourceId, string id, long sequence, long maxAgeMs, long expiresAtMs,
        long notBeforeMs, bool requireHeading, bool requireHealth, uint[] actorIds,
        (string ZoneId, string TargetName)? namedTarget = null, uint? bnpcId = null)
    {
        SourceId = sourceId;
        Id = id;
        Sequence = sequence;
        MaxAgeMs = maxAgeMs;
        ExpiresAtMs = expiresAtMs;
        NotBeforeMs = notBeforeMs;
        RequireHeading = requireHeading;
        RequireHealth = requireHealth;
        ActorIds = actorIds;
        NamedTarget = namedTarget;
        BNpcId = bnpcId;
    }

    /// <summary>Connection that issued the request.</summary>
    public string SourceId { get; }
    /// <summary>Correlation token within the connection.</summary>
    public string Id { get; }
    /// <summary>Sequence of the input that issued this query attempt.</summary>
    public long Sequence { get; }
    /// <summary>Maximum age of a usable measurement in the source clock.</summary>
    public long MaxAgeMs { get; }
    /// <summary>Inclusive acquisition deadline in the source clock, already clamped by the engine.</summary>
    public long ExpiresAtMs { get; }
    /// <summary>Earliest measurement that can describe the requested state.</summary>
    public long NotBeforeMs { get; }

    /// <summary>Future samples cannot satisfy a freshness requirement.</summary>
    public bool AcceptsSample(long sampledAtMs, long nowMs) =>
        sampledAtMs >= NotBeforeMs && sampledAtMs <= nowMs && nowMs - sampledAtMs <= MaxAgeMs;
    private uint[] ActorIds { get; }
    private uint? BNpcId { get; }
    private bool RequireHeading { get; }
    private bool RequireHealth { get; }
    internal (string ZoneId, string TargetName)? NamedTarget { get; }

    /// <summary>Checks wire bounds before reading any snapshot.</summary>
    public static PositionQueryRequest? Parse(string value)
    {
        // Bound the wire request by source/token fields and all native actor slots, not a 24-player party.
        if (value.Length > 32 + 1 + 16 + 1 + 128 + 1 + 16 + 1 + 16 + 1 + 16 + 1 + 128 + 1 + MaximumActors * 9)
        {
            return null;
        }
        string[] fields = value.Split(['|'], 8);
        if (fields.Length != 8 || fields[0].Length != 32 || !Guid.TryParseExact(fields[0], "N", out _))
        {
            return null;
        }
        if (!long.TryParse(fields[3], NumberStyles.None, CultureInfo.InvariantCulture, out long maxAgeMs)
            || maxAgeMs > 9_007_199_254_740_991
            || !long.TryParse(fields[4], NumberStyles.None, CultureInfo.InvariantCulture, out long expiresAtMs)
            || expiresAtMs > 9_007_199_254_740_991
            || !long.TryParse(fields[5], NumberStyles.None, CultureInfo.InvariantCulture, out long notBeforeMs)
            || notBeforeMs > 9_007_199_254_740_991)
        {
            return null;
        }
        if (!long.TryParse(fields[1], NumberStyles.None, CultureInfo.InvariantCulture, out long sequence)
            || sequence > 9_007_199_254_740_991 || fields[2].Length is < 1 or > 128)
        {
            return null;
        }
        // The ID is opaque; only transport delimiters and JSON-unsafe characters are excluded.
        foreach (char character in fields[2])
        {
            if (character is not (>= 'A' and <= 'Z' or >= 'a' and <= 'z' or >= '0' and <= '9' or '_' or '.' or ':' or '-'))
            {
                return null;
            }
        }
        bool requireHeading = false;
        bool requireHealth = false;
        foreach (string field in fields[6].Split(','))
        {
            switch (field)
            {
                case "heading": requireHeading = true; break;
                case "health": requireHealth = true; break;
                case "" when fields[6].Length == 0: break;
                default: return null;
            }
        }
        if (fields[7].StartsWith("name:", StringComparison.Ordinal))
        {
            string[] selection = fields[7].Split([':'], 3);
            if (requireHeading || requireHealth || selection.Length != 3 || selection[1].Length > 8
                || !uint.TryParse(selection[1], NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture, out uint zoneId)
                || zoneId == 0 || selection[2].Length is < 1 or > 128)
            {
                return null;
            }
            return new PositionQueryRequest(fields[0], fields[2], sequence, maxAgeMs, expiresAtMs, notBeforeMs, requireHeading, requireHealth, [],
                (zoneId.ToString("X", CultureInfo.InvariantCulture), selection[2]));
        }
        if (fields[7].StartsWith("npc:", StringComparison.Ordinal))
        {
            string selection = fields[7].Substring(4);
            if (selection.Length is < 1 or > 8
                || !uint.TryParse(selection, NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture, out uint bnpcId)
                || bnpcId == 0)
            {
                return null;
            }
            return new PositionQueryRequest(fields[0], fields[2], sequence, maxAgeMs, expiresAtMs, notBeforeMs, requireHeading, requireHealth, [], bnpcId: bnpcId);
        }
        string[] names = fields[7].Split(',');
        if (names.Length < 1 || names.Length > MaximumActors)
        {
            return null;
        }
        HashSet<uint> seen = [];
        uint[] ids = new uint[names.Length];
        for (int i = 0; i < names.Length; i++)
        {
            if (names[i].Length != 8
                || !uint.TryParse(names[i], NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture, out uint id)
                || !seen.Add(id))
            {
                return null;
            }
            ids[i] = id;
        }
        return new PositionQueryRequest(fields[0], fields[2], sequence, maxAgeMs, expiresAtMs, notBeforeMs, requireHeading, requireHealth, ids);
    }

    internal string FormatDistance(double distance, long sampledAtMs) =>
        FormattableString.Invariant($"{{\"requestId\":\"{Id}\",\"result\":{{\"kind\":\"distance\",\"distance\":{distance:R},\"sampledAtMs\":{sampledAtMs}}}}}");

    /// <summary>Returns the full requested coverage or an explicit unavailable outcome.</summary>
    public string FormatReply(IReadOnlyDictionary<uint, Dictionary<string, string>>? actors, long sampledAtMs) =>
        TryFormatReply(actors, sampledAtMs, out string reply)
            ? reply
            : FormattableString.Invariant($"{{\"requestId\":\"{Id}\",\"result\":{{\"kind\":\"unavailable\"}}}}");

    /// <summary>Missing requested coordinates leave acquisition pending; an empty NPC selection is a valid observation.</summary>
    public bool TryFormatReply(IReadOnlyDictionary<uint, Dictionary<string, string>>? actors, long sampledAtMs, out string reply)
    {
        reply = string.Empty;
        StringBuilder positions = new();
        if (actors is null)
        {
            return false;
        }
        List<uint> selected = new(ActorIds);
        if (BNpcId is uint npcId)
        {
            foreach (KeyValuePair<uint, Dictionary<string, string>> actor in actors)
            {
                if (actor.Value.TryGetValue("BNpcID", out string? raw)
                    && uint.TryParse(raw, NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture, out uint kind)
                    && kind == npcId)
                {
                    selected.Add(actor.Key);
                }
            }
        }
        foreach (uint id in selected)
        {
            if (!actors.TryGetValue(id, out Dictionary<string, string>? fields)
                || !ReadAxis(fields, "PosX", out double x) || !ReadAxis(fields, "PosY", out double y))
            {
                return false;
            }
            if (positions.Length > 0)
            {
                positions.Append(',');
            }
            positions.Append(FormattableString.Invariant($"{{\"actorId\":\"{id:X8}\",\"sampledAtMs\":{sampledAtMs},\"x\":{x:R},\"y\":{y:R}"));
            if (ReadAxis(fields, "PosZ", out double z))
            {
                positions.Append(FormattableString.Invariant($",\"z\":{z:R}"));
            }
            if (BNpcId is uint selectedNpcId)
            {
                positions.Append(FormattableString.Invariant($",\"bnpcId\":{selectedNpcId}"));
            }
            bool hasHeading = ReadAxis(fields, "Heading", out double heading);
            bool hasMaximumHp = ReadHp(fields, "MaxHP", out uint maximum);
            bool hasHealth = ReadHp(fields, "CurrentHP", out uint current) && hasMaximumHp
                && maximum > 0 && current <= maximum;
            if ((RequireHeading && !hasHeading) || (RequireHealth && !hasHealth))
            {
                return false;
            }
            if (hasHeading)
            {
                positions.Append(FormattableString.Invariant($",\"heading\":{heading:R}"));
            }
            if (hasHealth)
            {
                positions.Append(FormattableString.Invariant($",\"health\":{{\"current\":{current},\"maximum\":{maximum}}}"));
            }
            positions.Append('}');
        }
        reply = FormattableString.Invariant($"{{\"requestId\":\"{Id}\",\"result\":{{\"kind\":\"positions\",\"sampledAtMs\":{sampledAtMs},\"positions\":[{positions}]}}}}");
        return true;
    }

    private static bool ReadAxis(Dictionary<string, string> fields, string key, out double value) =>
        double.TryParse(fields.TryGetValue(key, out string? raw) ? raw : null, NumberStyles.Float, CultureInfo.InvariantCulture, out value)
        && !double.IsNaN(value) && !double.IsInfinity(value);

    private static bool ReadHp(Dictionary<string, string> fields, string key, out uint value) =>
        uint.TryParse(fields.TryGetValue(key, out string? raw) ? raw : null, NumberStyles.None, CultureInfo.InvariantCulture, out value);
}
