using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace Rangbot.Host;

/// <summary>A bounded request for positions or distance from the current source.</summary>
public sealed class PositionQueryRequest
{
    private const int MaximumActors = FfxivMemoryLayout.CombatantTableSize / sizeof(ulong);

    private PositionQueryRequest(string sourceId, string id, long sequence, uint[] actorIds,
        (string ZoneId, string TargetName)? namedTarget = null, uint? bnpcId = null)
    {
        SourceId = sourceId;
        Id = id;
        Sequence = sequence;
        ActorIds = actorIds;
        NamedTarget = namedTarget;
        BNpcId = bnpcId;
    }

    /// <summary>Connection that issued the request.</summary>
    public string SourceId { get; }
    /// <summary>Correlation token within the connection.</summary>
    public string Id { get; }
    /// <summary>Sequence of the input that admitted the invocation.</summary>
    public long Sequence { get; }
    private uint[] ActorIds { get; }
    private uint? BNpcId { get; }
    internal (string ZoneId, string TargetName)? NamedTarget { get; }

    /// <summary>Checks wire bounds before reading any snapshot.</summary>
    public static PositionQueryRequest? Parse(string value)
    {
        // Bound the wire request by source/token fields and all native actor slots, not a 24-player party.
        if (value.Length > 32 + 1 + 128 + 1 + MaximumActors * 9)
        {
            return null;
        }
        string[] fields = value.Split(['|'], 3);
        if (fields.Length != 3 || fields[0].Length != 32 || !Guid.TryParseExact(fields[0], "N", out _))
        {
            return null;
        }
        string[] token = fields[1].Split(':');
        if (token.Length is < 2 or > 3
            || !long.TryParse(token[0], NumberStyles.None, CultureInfo.InvariantCulture, out long sequence)
            || sequence > 9_007_199_254_740_991
            || !int.TryParse(token[1], NumberStyles.None, CultureInfo.InvariantCulture, out _)
            || (token.Length == 3 && !int.TryParse(token[2], NumberStyles.None, CultureInfo.InvariantCulture, out _)))
        {
            return null;
        }
        if (fields[2].StartsWith("name:", StringComparison.Ordinal))
        {
            string[] selection = fields[2].Split([':'], 3);
            if (selection.Length != 3 || selection[1].Length > 8
                || !uint.TryParse(selection[1], NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture, out uint zoneId)
                || zoneId == 0 || selection[2].Length is < 1 or > 128)
            {
                return null;
            }
            return new PositionQueryRequest(fields[0], fields[1], sequence, [],
                (zoneId.ToString("X", CultureInfo.InvariantCulture), selection[2]));
        }
        if (fields[2].StartsWith("npc:", StringComparison.Ordinal))
        {
            string selection = fields[2].Substring(4);
            if (selection.Length is < 1 or > 8
                || !uint.TryParse(selection, NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture, out uint bnpcId)
                || bnpcId == 0)
            {
                return null;
            }
            return new PositionQueryRequest(fields[0], fields[1], sequence, [], bnpcId: bnpcId);
        }
        string[] names = fields[2].Split(',');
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
        return new PositionQueryRequest(fields[0], fields[1], sequence, ids);
    }

    internal string FormatDistance(double distance, long sampledAtMs) =>
        FormattableString.Invariant($"{{\"requestId\":\"{Id}\",\"result\":{{\"kind\":\"distance\",\"distance\":{distance:R},\"sampledAtMs\":{sampledAtMs}}}}}");

    /// <summary>Returns the full requested coverage or an explicit unavailable outcome.</summary>
    public string FormatReply(IReadOnlyDictionary<uint, Dictionary<string, string>>? actors, long sampledAtMs)
    {
        StringBuilder positions = new();
        if (actors is null)
        {
            return FormattableString.Invariant($"{{\"requestId\":\"{Id}\",\"result\":{{\"kind\":\"unavailable\"}}}}");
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
                return FormattableString.Invariant($"{{\"requestId\":\"{Id}\",\"result\":{{\"kind\":\"unavailable\"}}}}");
            }
            if (positions.Length > 0)
            {
                positions.Append(',');
            }
            positions.Append(FormattableString.Invariant($"{{\"actorId\":\"{id:X8}\",\"sampledAtMs\":{sampledAtMs},\"x\":{x:R},\"y\":{y:R}"));
            if (BNpcId is uint selectedNpcId)
            {
                positions.Append(FormattableString.Invariant($",\"bnpcId\":{selectedNpcId}"));
            }
            if (ReadAxis(fields, "Heading", out double heading))
            {
                positions.Append(FormattableString.Invariant($",\"heading\":{heading:R}"));
            }
            if (ReadHp(fields, "CurrentHP", out uint current) && ReadHp(fields, "MaxHP", out uint maximum)
                && maximum > 0 && current <= maximum)
            {
                positions.Append(FormattableString.Invariant($",\"health\":{{\"current\":{current},\"maximum\":{maximum}}}"));
            }
            positions.Append('}');
        }
        return FormattableString.Invariant($"{{\"requestId\":\"{Id}\",\"result\":{{\"kind\":\"positions\",\"positions\":[{positions}]}}}}");
    }

    private static bool ReadAxis(Dictionary<string, string> fields, string key, out double value) =>
        double.TryParse(fields.TryGetValue(key, out string? raw) ? raw : null, NumberStyles.Float, CultureInfo.InvariantCulture, out value)
        && !double.IsNaN(value) && !double.IsInfinity(value);

    private static bool ReadHp(Dictionary<string, string> fields, string key, out uint value) =>
        uint.TryParse(fields.TryGetValue(key, out string? raw) ? raw : null, NumberStyles.None, CultureInfo.InvariantCulture, out value);
}
