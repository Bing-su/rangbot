using System.IO;
using System.Runtime.Serialization.Json;
using System.Text;

namespace Rangbot.Host;

// Builds one IPC payload. The input queue owns the lock and decides when to flush or discard it.
internal sealed class ImportedLogBatch(int maxCharacters)
{
    private const string Header = "{\"type\":\"ImportedLogLines\",\"logLines\":[";
    private const string Footer = "]}";
    private static readonly int EnvelopeSize = Header.Length + Footer.Length;
    private readonly StringBuilder lines = new();

    internal static string EncodeLine(string line)
    {
        using MemoryStream stream = new();
        new DataContractJsonSerializer(typeof(string)).WriteObject(stream, line);
        return Encoding.UTF8.GetString(stream.ToArray());
    }

    internal bool FitsAlone(string encoded) => encoded.Length <= maxCharacters - EnvelopeSize;

    // Count escaped JSON and its separator so the serialized payload fits the IPC limit.
    internal bool FitsInBatch(string encoded)
        => lines.Length == 0 || (long)EnvelopeSize + lines.Length + 1 + encoded.Length <= maxCharacters;

    internal void Append(string encoded)
    {
        if (lines.Length > 0)
        {
            lines.Append(',');
        }
        lines.Append(encoded);
    }

    internal void Clear() => lines.Clear();

    internal string? TakePayload()
    {
        if (lines.Length == 0)
        {
            return null;
        }
        string payload = Header + lines.ToString() + Footer;
        lines.Clear();
        return payload;
    }
}
