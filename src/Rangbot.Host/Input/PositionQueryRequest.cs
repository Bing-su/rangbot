using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace Rangbot.Host;

/// <summary>A bounded request for positions from a source-local combatant snapshot.</summary>
public sealed class PositionQueryRequest
{
    private PositionQueryRequest(string sourceId, string id, long sequence, uint[] actorIds)
    {
        SourceId = sourceId;
        Id = id;
        Sequence = sequence;
        ActorIds = actorIds;
    }

    /// <summary>Connection that issued the request.</summary>
    public string SourceId { get; }
    /// <summary>Correlation token within the connection.</summary>
    public string Id { get; }
    /// <summary>Sequence of the input that admitted the invocation.</summary>
    public long Sequence { get; }
    private uint[] ActorIds { get; }

    /// <summary>Checks wire bounds before reading any snapshot.</summary>
    public static PositionQueryRequest? Parse(string value)
    {
        if (value.Length > 320)
        {
            return null;
        }
        string[] fields = value.Split('|');
        if (fields.Length != 3 || fields[0].Length != 32 || !Guid.TryParseExact(fields[0], "N", out _))
        {
            return null;
        }
        string[] token = fields[1].Split(':');
        if (token.Length != 2
            || !long.TryParse(token[0], NumberStyles.None, CultureInfo.InvariantCulture, out long sequence)
            || sequence > 9_007_199_254_740_991
            || !int.TryParse(token[1], NumberStyles.None, CultureInfo.InvariantCulture, out _))
        {
            return null;
        }
        string[] names = fields[2].Split(',');
        if (names.Length is < 1 or > 24)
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

    /// <summary>Returns the full requested coverage or an explicit unavailable outcome.</summary>
    public string FormatReply(IReadOnlyDictionary<uint, Dictionary<string, string>>? actors, long sampledAtMs)
    {
        StringBuilder positions = new();
        foreach (uint id in ActorIds)
        {
            if (actors is null || !actors.TryGetValue(id, out Dictionary<string, string>? fields)
                || !ReadAxis(fields, "PosX", out double x) || !ReadAxis(fields, "PosY", out double y))
            {
                return FormattableString.Invariant($"{{\"requestId\":\"{Id}\",\"result\":{{\"kind\":\"unavailable\"}}}}");
            }
            if (positions.Length > 0)
            {
                positions.Append(',');
            }
            positions.Append(FormattableString.Invariant($"{{\"actorId\":\"{id:X8}\",\"sampledAtMs\":{sampledAtMs},\"x\":{x:R},\"y\":{y:R}}}"));
        }
        return FormattableString.Invariant($"{{\"requestId\":\"{Id}\",\"result\":{{\"kind\":\"positions\",\"positions\":[{positions}]}}}}");
    }

    private static bool ReadAxis(Dictionary<string, string> fields, string key, out double value) =>
        double.TryParse(fields.TryGetValue(key, out string? raw) ? raw : null, NumberStyles.Float, CultureInfo.InvariantCulture, out value)
        && !double.IsNaN(value) && !double.IsInfinity(value);
}
