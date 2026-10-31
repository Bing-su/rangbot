using System;
using System.Drawing;
using System.Globalization;

namespace Cactbot3.Host;

/// <summary>Checks whether enough of an overlay remains reachable on a display.</summary>
public static class OverlayPosition
{
    private const int MinimumVisible = 32;

    /// <summary>Serializes a position obtained from the local window using invariant integers.</summary>
    public static string ToStatusJson(int left, int top) => string.Format(CultureInfo.InvariantCulture,
        "{{\"kind\":\"positionStatus\",\"enabled\":false,\"position\":{{\"left\":{0},\"top\":{1}}}}}", left, top);

    /// <summary>Requires a 32-by-32 intersection and uses long arithmetic for extreme coordinates.</summary>
    public static bool IsVisible(Rectangle overlay, Rectangle display)
    {
        if (overlay.Width <= 0 || overlay.Height <= 0 || display.Width <= 0 || display.Height <= 0)
        {
            return false;
        }
        long left = Math.Max((long)overlay.Left, display.Left);
        long top = Math.Max((long)overlay.Top, display.Top);
        long right = Math.Min((long)overlay.Left + overlay.Width, (long)display.Left + display.Width);
        long bottom = Math.Min((long)overlay.Top + overlay.Height, (long)display.Top + display.Height);
        return right - left >= MinimumVisible && bottom - top >= MinimumVisible;
    }
}
