using System.Text.Json;

namespace Rangbot.Host;

internal static class BroadcastInput
{
    internal static bool IsValid(string payload)
    {
        if (payload.Length > 64 * 1024)
        {
            return false;
        }
        try
        {
            using JsonDocument document = JsonDocument.Parse(payload, new JsonDocumentOptions { MaxDepth = 32 });
            if (document.RootElement.ValueKind != JsonValueKind.Object)
            {
                return false;
            }
            bool type = false;
            bool source = false;
            bool message = false;
            foreach (JsonProperty property in document.RootElement.EnumerateObject())
            {
                switch (property.Name)
                {
                    case "type" when !type && property.Value.ValueKind == JsonValueKind.String
                        && property.Value.ValueEquals("BroadcastMessage"):
                        type = true;
                        break;
                    case "source" when !source && property.Value.ValueKind == JsonValueKind.String:
                        source = true;
                        break;
                    case "msg" when !message && IsSupportedMessage(property.Value):
                        message = true;
                        break;
                    default:
                        return false;
                }
            }
            return type && source && message;
        }
        catch (JsonException)
        {
            return false;
        }
    }

    private static bool IsSupportedMessage(JsonElement value)
    {
        // Validate without reserializing so large integer tokens reach the engine intact.
        switch (value.ValueKind)
        {
            case JsonValueKind.Number:
                return value.TryGetDouble(out double number) && !double.IsNaN(number) && !double.IsInfinity(number);
            case JsonValueKind.Object:
                foreach (JsonProperty property in value.EnumerateObject())
                {
                    if (property.NameEquals("__proto__") || !IsSupportedMessage(property.Value))
                    {
                        return false;
                    }
                }
                break;
            case JsonValueKind.Array:
                foreach (JsonElement item in value.EnumerateArray())
                {
                    if (!IsSupportedMessage(item))
                    {
                        return false;
                    }
                }
                break;
        }
        return true;
    }
}
