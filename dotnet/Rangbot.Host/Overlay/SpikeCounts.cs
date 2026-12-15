using System.Collections.Generic;
using System.Text.Json;

namespace Rangbot.Host;

/// <summary>Describes readiness of the independent server packet path.</summary>
public enum PacketProfileStatus
{
    /// <summary>The packet callback or input stream is unavailable.</summary>
    Unavailable,
    /// <summary>The host has yet to observe the active game build.</summary>
    WaitingForBuild,
    /// <summary>The build was observed but its packet profile could not be activated.</summary>
    ProfileUnavailable,
    /// <summary>The host has activated a profile for the observed build.</summary>
    Active,
}

/// <summary>Serializes aggregate callback diagnostics without retaining log content.</summary>
public static class SpikeCounts
{
    /// <summary>Produces the diagnostic message accepted by the web preview.</summary>
    public static string ToJson(long live, long imported, long networkZone, long networkCast, long parsedZone,
        long parsedCast, PacketProfileStatus packetProfile, string? sourceId = null, string? logLanguage = null)
    {
        Dictionary<string, object> counts = new()
        {
            ["kind"] = "spikeCounts",
            ["live"] = live,
            ["imported"] = imported,
            ["shapes"] = new { networkZone, networkCast, parsedZone, parsedCast },
            ["packetProfile"] = packetProfile.ToString(),
        };
        if (sourceId is not null)
        {
            counts["gameLogLanguage"] = new { sourceId, locale = logLanguage };
        }
        return JsonSerializer.Serialize(counts);
    }
}
