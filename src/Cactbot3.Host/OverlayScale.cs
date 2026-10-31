using System;
using System.Drawing;
using System.Globalization;

namespace Cactbot3.Host;

/// <summary>Restricts overlay sizes to the controls supported by the web settings.</summary>
public static class OverlayScale
{
    private static readonly int[] Supported = [75, 100, 125, 150];

    /// <summary>Converts a supported percentage to the corresponding fixed-frame window size.</summary>
    public static bool TryGetSize(string value, out Size size)
    {
        size = Size.Empty;
        if (!int.TryParse(value, NumberStyles.None, CultureInfo.InvariantCulture, out int percent)
            || Array.IndexOf(Supported, percent) < 0)
        {
            return false;
        }
        size = new Size(380 * percent / 100, 440 * percent / 100);
        return true;
    }

    /// <summary>Accepts only frame dimensions corresponding to supported window sizes.</summary>
    public static bool IsSupportedSize(uint width, uint height)
    {
        foreach (int percent in Supported)
        {
            if (width == (uint)(380 * percent / 100) && height == (uint)(440 * percent / 100))
            {
                return true;
            }
        }
        return false;
    }
}
