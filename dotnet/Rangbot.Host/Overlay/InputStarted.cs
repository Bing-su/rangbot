using System.Text.Json;

namespace Rangbot.Host;

/// <summary>Starts a source with the language observed before the first ordered input.</summary>
public static class InputStarted
{
    /// <summary>A null language indicates that detection is still unavailable.</summary>
    public static string ToJson(string sourceId, string? logLanguage)
        => JsonSerializer.Serialize(new { kind = "inputStarted", sourceId, logLanguage });
}
