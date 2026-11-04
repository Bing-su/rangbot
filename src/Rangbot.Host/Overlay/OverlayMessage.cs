using System;
using System.IO;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Text;

namespace Rangbot.Host;

/// <summary>Validates a display update from the local web engine.</summary>
[DataContract]
public sealed class OverlayMessage
{
    [DataMember(Name = "sourceId", IsRequired = true)]
    private string? SourceId { get; set; }
    /// <summary>The input sequence reflected by this update.</summary>
    [DataMember(Name = "sequence", IsRequired = true)]
    public long Sequence { get; private set; }
    /// <summary>The source-clock expiration, or null for an empty display.</summary>
    [DataMember(Name = "expiresMs", IsRequired = true)]
    public long? ExpiresMs { get; private set; }
    [DataMember(Name = "image", IsRequired = true)]
    private string? EncodedImage { get; set; }
    /// <summary>The PNG frame, or null for an empty display.</summary>
    public byte[]? Image { get; private set; }

    /// <summary>Rejects stale, oversized, mismatched, or inconsistent updates.</summary>
    public static OverlayMessage? Parse(string json, string expectedSource, long previousSequence, long nowMs) =>
        Parse(json, expectedSource, previousSequence, nowMs, out _);

    internal static OverlayMessage? Parse(string json, string expectedSource, long previousSequence, long nowMs, out bool obsolete)
    {
        obsolete = false;
        if (json.Length > 280_000)
        {
            return null;
        }
        try
        {
            using MemoryStream stream = new(Encoding.UTF8.GetBytes(json));
            OverlayMessage? message = new DataContractJsonSerializer(typeof(OverlayMessage)).ReadObject(stream) as OverlayMessage;
            if (message is null || string.IsNullOrEmpty(message.SourceId) || message.Sequence < 1 || nowMs < 0)
            {
                return null;
            }
            if (message.SourceId != expectedSource || message.Sequence < previousSequence)
            {
                obsolete = true;
                return null;
            }
            if (message.EncodedImage is null && message.ExpiresMs is null)
            {
                return message;
            }
            if (message.EncodedImage is not null)
            {
                message.Image = Convert.FromBase64String(message.EncodedImage);
            }
            if (message.Image is null || !IsFrame(message.Image) || message.ExpiresMs is null
                || message.ExpiresMs <= nowMs || message.ExpiresMs - nowMs > 4000)
            {
                return null;
            }
            return message;
        }
        catch (Exception error) when (error is SerializationException || error is FormatException || error is OverflowException || error is System.Xml.XmlException)
        {
            return null;
        }
    }

    private static bool IsFrame(byte[] data)
    {
        byte[] header = [137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82];
        if (data.Length < header.Length + 8 || data.Length > 200_000)
        {
            return false;
        }
        for (int index = 0; index < header.Length; index++)
        {
            if (data[index] != header[index])
            {
                return false;
            }
        }
        uint width = ReadUInt32(data, 16);
        uint height = ReadUInt32(data, 20);
        return OverlayScale.IsSupportedSize(width, height);
    }

    private static uint ReadUInt32(byte[] data, int offset) =>
        ((uint)data[offset] << 24) | ((uint)data[offset + 1] << 16) | ((uint)data[offset + 2] << 8) | data[offset + 3];
}
