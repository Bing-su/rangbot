using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;

namespace Rangbot.Host;

internal sealed class CombatantChanges
{
    private static readonly string[] PositionFields = ["PosX", "PosY", "PosZ", "Heading"];
    private readonly Dictionary<uint, (long At, Dictionary<string, string> Fields)> previous = new();

    internal void Clear() => previous.Clear();

    internal IReadOnlyList<string> Observe(DateTime time, long elapsed, bool inCombat, IReadOnlyDictionary<uint, Dictionary<string, string>>? snapshot)
    {
        List<string> lines = new();
        // An unavailable snapshot cannot prove that an actor disappeared.
        if (snapshot is null)
        {
            return lines;
        }
        foreach (KeyValuePair<uint, Dictionary<string, string>> actor in snapshot)
        {
            uint id = actor.Key;
            Dictionary<string, string> fields = actor.Value;
            bool completePosition = PositionFields.All(fields.ContainsKey);
            if (!previous.TryGetValue(id, out (long At, Dictionary<string, string> Fields) last))
            {
                previous.Add(id, (elapsed, new Dictionary<string, string>(fields, StringComparer.Ordinal)));
                // Zero is a measured coordinate. Preserve the whole group when the first read is complete.
                lines.Add(Format(time, "Add", id, fields.Where(field => !IsDefault(field)
                    || (completePosition && PositionFields.Contains(field.Key, StringComparer.Ordinal)))));
                continue;
            }
            long age = elapsed - last.At;
            // A recovered group establishes a baseline. Movement throttling starts after that sample.
            bool positionRecovered = completePosition && !PositionFields.All(last.Fields.ContainsKey);
            bool positionChanged = positionRecovered
                || (completePosition && age > (inCombat ? 250 : 1250)
                    && PositionChanged(last.Fields, fields, inCombat));
            bool fieldChanged = fields.Any(field => TriggersChange(field.Key, age, inCombat)
                && IsChanged(last.Fields, field));
            if (!positionChanged && !fieldChanged)
            {
                continue;
            }
            lines.Add(Format(time, "Change", id, fields.Where(field => IsChanged(last.Fields, field)
                || (positionChanged && PositionFields.Contains(field.Key, StringComparer.Ordinal)))));
            // Retain the last known field across an unavailable individual read.
            foreach (KeyValuePair<string, string> field in fields)
            {
                // A position baseline must come from one read, even if another field triggers an update.
                if (completePosition || !PositionFields.Contains(field.Key, StringComparer.Ordinal))
                {
                    last.Fields[field.Key] = field.Value;
                }
            }
            previous[id] = (elapsed, last.Fields);
        }
        foreach (uint id in previous.Keys.Where(id => !snapshot.ContainsKey(id)).OrderBy(id => id).ToArray())
        {
            previous.Remove(id);
            lines.Add(Format(time, "Remove", id, []));
        }
        return lines;
    }

    private static bool IsChanged(Dictionary<string, string> previousFields, KeyValuePair<string, string> field)
        => !previousFields.TryGetValue(field.Key, out string? value) || value != field.Value;

    private static bool IsDefault(KeyValuePair<string, string> field)
        => field.Key == "Name" ? field.Value.Length == 0 : field.Value is "0" or "0.0000" or "-0.0000";

    private static bool TriggersChange(string field, long age, bool inCombat)
        => field switch
        {
            // Job changes must publish on their own; e.g. BRD -> WHM can change trigger eligibility while stationary.
            "Job" => true,
            "BNpcNameID" or "TransformationId" or "WeaponId" or "PCTargetID" or "NPCTargetID" or "ModelStatus"
                => age >= (inCombat ? 0 : 1000),
            "OwnerID" or "Type" or "Status" or "Name" or "Radius" or "BNpcID" or "CurrentMP" or "IsCasting1"
                => age >= (inCombat ? 1000 : 5000),
            _ => false,
        };

    private static bool PositionChanged(Dictionary<string, string> oldFields, Dictionary<string, string> fields, bool inCombat)
    {
        double distanceSquared = 0;
        foreach (string key in PositionFields.Take(3))
        {
            if (!TryDifference(oldFields, fields, key, out double distance))
            {
                return false;
            }
            distanceSquared += distance * distance;
        }
        if (distanceSquared > 0)
        {
            return distanceSquared > (inCombat ? 25 : 225);
        }
        return inCombat && TryDifference(oldFields, fields, "Heading", out double heading)
            && Math.Abs(Math.IEEERemainder(heading, 2 * Math.PI)) >= Math.PI / 4;
    }

    private static bool TryDifference(Dictionary<string, string> oldFields, Dictionary<string, string> fields, string key, out double difference)
    {
        difference = 0;
        if (!oldFields.TryGetValue(key, out string? before) || !fields.TryGetValue(key, out string? after)
            || !double.TryParse(before, NumberStyles.Float, CultureInfo.InvariantCulture, out double oldValue)
            || !double.TryParse(after, NumberStyles.Float, CultureInfo.InvariantCulture, out double value))
        {
            return false;
        }
        difference = value - oldValue;
        return true;
    }

    private static string Format(DateTime time, string change, uint id, IEnumerable<KeyValuePair<string, string>> fields)
        => FormattableString.Invariant($"[{time:HH:mm:ss.fff}] 261 105:{change}:{id:X8}")
            // CurrentHP belongs to private snapshot queries. Keep the existing line 261 projection.
            + string.Concat(fields.Where(field => field.Key != "CurrentHP")
                .OrderBy(field => field.Key, StringComparer.Ordinal).Select(field => $":{field.Key}:{field.Value}"));
}
