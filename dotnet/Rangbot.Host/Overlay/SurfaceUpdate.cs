using System;
using System.IO;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Text;

namespace Rangbot.Host;

/// <summary>A bounded descriptor for RGBA pixels already written into shared memory.</summary>
[DataContract]
public sealed class SurfaceUpdate
{
    /// <summary>Bytes reserved for each independently acknowledged surface.</summary>
    public const int Capacity = 900 * 1600 * 4;

    /// <summary>The independently acknowledged pixel channel.</summary>
    [DataMember(Name = "surface", IsRequired = true)] public string Surface { get; private set; } = "";

    /// <summary>The authoritative input session.</summary>
    [DataMember(Name = "sourceId", IsRequired = true)] public string SourceId { get; private set; } = "";

    /// <summary>The input checkpoint represented by these pixels.</summary>
    [DataMember(Name = "sequence", IsRequired = true)] public long Sequence { get; private set; }

    /// <summary>The monotonically increasing presentation version.</summary>
    [DataMember(Name = "frameId", IsRequired = true)] public long FrameId { get; private set; }

    /// <summary>The pixel width, bounded by shared buffer capacity.</summary>
    [DataMember(Name = "width", IsRequired = true)] public int Width { get; private set; }

    /// <summary>The pixel height, bounded by shared buffer capacity.</summary>
    [DataMember(Name = "height", IsRequired = true)] public int Height { get; private set; }

    /// <summary>The source-clock expiry, absent only for positioning previews.</summary>
    [DataMember(Name = "expiresMs", IsRequired = true)] public long? ExpiresMs { get; private set; }

    /// <summary>Whether these pixels belong to an explicit positioning session.</summary>
    [DataMember(Name = "preview", IsRequired = true)] public bool Preview { get; private set; }

    /// <summary>Whether to present the shared pixels in the temporary diagnostic window.</summary>
    public bool Diagnostic => Surface == "diagnostic";

    /// <summary>Whether this frame clears the surface.</summary>
    public bool IsClear => Height <= 2;

    /// <summary>Rejects invalid descriptors before any shared memory is read.</summary>
    public static SurfaceUpdate? Parse(string json)
    {
        if (json.Length > 4096)
        {
            return null;
        }

        try
        {
            using MemoryStream input = new(Encoding.UTF8.GetBytes(json));
            SurfaceUpdate? result = new DataContractJsonSerializer(typeof(SurfaceUpdate)).ReadObject(input) as SurfaceUpdate;
            if (result is null || result.Surface is not ("timeline" or "alerts" or "diagnostic")
                || string.IsNullOrEmpty(result.SourceId) || result.SourceId.Length > 256
                || result.FrameId < 1 || result.Sequence < 0 || (!result.Preview && result.Sequence == 0)
                || (result.Diagnostic && (!result.Preview || result.IsClear || result.ExpiresMs is not null))
                || result.Width is < 1 or > 900 || result.Height is < 1 or > 1600
                || result.Width * result.Height * 4 > Capacity)
            {
                return null;
            }

            return result;
        }
        catch (Exception error) when (error is SerializationException || error is System.Xml.XmlException || error is OverflowException)
        {
            return null;
        }
    }

    /// <summary>Returns null for obsolete work or an unavailable source; false for invalid checkpoints.</summary>
    public bool? CanPresent(string? expectedSource, long previousSequence, long lastSentSequence, long previousFrame, long nowMs)
    {
        // Delayed frames are harmless during loss/reconnect and must not disable a reusable surface.
        if (SourceId != expectedSource || Sequence < previousSequence || FrameId <= previousFrame
            || (ExpiresMs is long deadline && deadline <= nowMs)) { return null; }
        return Sequence <= lastSentSequence && ExpiresMs is long expires && expires - nowMs <= 4000;
    }

    /// <summary>Converts Canvas RGBA to Windows premultiplied BGRA, preserving soft edges.</summary>
    public static void Premultiply(byte[] pixels)
    {
        if (pixels.Length % 4 != 0)
        {
            throw new ArgumentException("RGBA pixels require four bytes each.", nameof(pixels));
        }

        for (int index = 0; index < pixels.Length; index += 4)
        {
            int red = pixels[index], alpha = pixels[index + 3];
            pixels[index] = (byte)((pixels[index + 2] * alpha + 127) / 255);
            pixels[index + 1] = (byte)((pixels[index + 1] * alpha + 127) / 255);
            pixels[index + 2] = (byte)((red * alpha + 127) / 255);
        }
    }
}
