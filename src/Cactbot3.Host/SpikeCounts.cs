using System.Globalization;

namespace Cactbot3.Host;

/// <summary>Serializes aggregate callback diagnostics without retaining log content.</summary>
public static class SpikeCounts
{
    /// <summary>Produces the diagnostic message accepted by the web preview.</summary>
    public static string ToJson(long live, long imported, long networkZone, long networkCast, long parsedZone, long parsedCast) =>
        string.Format(CultureInfo.InvariantCulture,
            "{{\"kind\":\"spikeCounts\",\"live\":{0},\"imported\":{1},\"shapes\":{{\"networkZone\":{2},\"networkCast\":{3},\"parsedZone\":{4},\"parsedCast\":{5}}}}}",
            live, imported, networkZone, networkCast, parsedZone, parsedCast);
}
