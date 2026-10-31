using System;
using System.Globalization;

namespace Cactbot3.Host;

/// <summary>A bounded request for the nearest named combatant in a particular source and territory.</summary>
public sealed class ProximityRequest
{
    private ProximityRequest(string sourceId, long watchId, string zoneId, string targetName)
    {
        SourceId = sourceId;
        WatchId = watchId;
        ZoneId = zoneId;
        TargetName = targetName;
    }

    /// <summary>Identifies the live source.</summary>
    public string SourceId { get; }
    /// <summary>Identifies the requesting watch.</summary>
    public long WatchId { get; }
    /// <summary>Identifies the expected territory.</summary>
    public string ZoneId { get; }
    /// <summary>Matches the target's exact game-log name.</summary>
    public string TargetName { get; }

    /// <summary>Parses the bounded wire format without accepting an empty target or unsafe identifier.</summary>
    public static ProximityRequest? Parse(string value)
    {
        if (value is null || value.Length > 256)
        {
            return null;
        }
        string[] fields = value.Split([':'], 4);
        if (fields.Length != 4 || fields[0].Length != 32 || !Guid.TryParseExact(fields[0], "N", out _)
            || !long.TryParse(fields[1], NumberStyles.None, CultureInfo.InvariantCulture, out long watchId)
            || watchId <= 0 || watchId > 9_007_199_254_740_991
            || fields[2].Length > 8 || !uint.TryParse(fields[2], NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture, out uint zoneId) || zoneId == 0
            || string.IsNullOrEmpty(fields[3]) || fields[3].Length > 128)
        {
            return null;
        }
        return new ProximityRequest(fields[0], watchId, zoneId.ToString("X", CultureInfo.InvariantCulture), fields[3]);
    }
}
