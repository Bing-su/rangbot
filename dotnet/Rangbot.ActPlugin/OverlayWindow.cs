using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using Rangbot.Host;

namespace Rangbot.ActPlugin;

// Per-pixel alpha avoids color-key fringes around Canvas text and translucent backgrounds.
internal sealed class OverlayWindow : Form
{
    private const int TransparentInput = 0x20;
    private const int ToolWindow = 0x80;
    private const int NoActivate = 0x08000000;
    private readonly LayeredSurface surface = new();
    private bool positioning;
    private Point positionBeforeMove;
    private Size sizeBeforeMove;
    private bool resizing;

    internal Action? GeometryChanged { get; set; }

    public OverlayWindow() : this(380) { }

    internal OverlayWindow(int logicalWidth)
    {
        FormBorderStyle = FormBorderStyle.None;
        ShowInTaskbar = false;
        TopMost = true;
        StartPosition = FormStartPosition.Manual;
        Location = new Point(30, 30);
        ClientSize = new Size(logicalWidth, 440);
        MinimumSize = new Size(240, 120);
        MaximumSize = new Size(900, 1600);
    }

    protected override bool ShowWithoutActivation => true;

    internal bool IsPositioning => positioning;

    internal bool IsPositionVisible => IsVisibleOnMonitor(Bounds);

    private static bool IsVisibleOnMonitor(Rectangle bounds)
    {
        foreach (Screen screen in Screen.AllScreens)
        {
            if (OverlayPosition.IsVisible(bounds, screen.WorkingArea))
            {
                return true;
            }
        }
        return false;
    }

    protected override CreateParams CreateParams
    {
        get
        {
            CreateParams parameters = base.CreateParams;
            parameters.ExStyle |= ToolWindow | NoActivate | 0x80000;
            if (!positioning)
            {
                parameters.ExStyle |= TransparentInput;
            }
            return parameters;
        }
    }

    public void SetPositioning(bool enabled)
    {
        if (positioning == enabled)
        {
            return;
        }
        if (enabled)
        {
            positionBeforeMove = Location;
            sizeBeforeMove = ClientSize;
        }
        positioning = enabled;
        RecreateHandle();
        Invalidate();
    }

    internal void CancelPositioning()
    {
        if (positioning)
        {
            Location = positionBeforeMove;
            ClientSize = sizeBeforeMove;
            SetPositioning(false);
        }
    }

    public bool TryRestorePosition(string value)
    {
        try
        {
            string[] coordinates = value.Split(',');
            if (positioning || coordinates.Length is not (2 or 4)
                || !int.TryParse(coordinates[0], NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out int left)
                || !int.TryParse(coordinates[1], NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out int top))
            {
                return false;
            }
            Size restoredSize = ClientSize;
            if (coordinates.Length == 4)
            {
                if (!int.TryParse(coordinates[2], NumberStyles.None, CultureInfo.InvariantCulture, out int width)
                    || !int.TryParse(coordinates[3], NumberStyles.None, CultureInfo.InvariantCulture, out int height)
                    || width is < 240 or > 900 || height is < 120 or > 1600) { return false; }
                restoredSize = new Size(width, height);
            }
            Rectangle candidate = new(left, top, restoredSize.Width, restoredSize.Height);
            if (!IsVisibleOnMonitor(candidate))
            {
                // Recover saved windows after a monitor is removed, rather than hiding the overlay.
                Rectangle area = Screen.FromRectangle(candidate).WorkingArea;
                candidate.Location = new Point(area.Left + 30, area.Top + 30);
            }
            Location = candidate.Location;
            ClientSize = restoredSize;
            return true;
        }
        catch (Exception)
        {
            // An unavailable display must not disconnect the live input stream.
            return false;
        }
    }

    public bool TrySetScale(string value)
    {
        // The browser scales text inside independently restored physical window bounds.
        return !IsDisposed && OverlayScale.TryGetSize(value, out _);
    }

    protected override void WndProc(ref Message message)
    {
        base.WndProc(ref message);
        if (message.Msg == 0x231) { resizing = true; }
        if (message.Msg == 0x232)
        {
            resizing = false;
            GeometryChanged?.Invoke();
        }
        if (positioning && message.Msg == 0x84 && message.Result == (IntPtr)1)
        {
            // Native hit testing keeps resizing and moving accessible without game-time controls.
            Point point = PointToClient(Cursor.Position);
            bool left = point.X < 8, right = point.X >= Width - 8;
            bool top = point.Y < 8, bottom = point.Y >= Height - 8;
            int hit = top ? (left ? 13 : right ? 14 : 12)
                : bottom ? (left ? 16 : right ? 17 : 15)
                : left ? 10 : right ? 11 : 2;
            message.Result = (IntPtr)hit;
        }
    }

    public void UpdateFrame(byte[]? png)
    {
        // PNG remains a one-shot diagnostic input; live animation uses shared RGBA pixels.
        if (png is null)
        {
            Size size = new(Math.Max(32, Width), Math.Max(32, Height));
            surface.Update(Handle, Location, size, new byte[size.Width * size.Height * 4]);
            return;
        }
        using MemoryStream stream = new(png);
        using Image decoded = Image.FromStream(stream);
        using Bitmap bitmap = new(decoded.Width, decoded.Height, PixelFormat.Format32bppArgb);
        using (Graphics graphics = Graphics.FromImage(bitmap))
        {
            graphics.DrawImageUnscaled(decoded, 0, 0);
        }

        BitmapData data = bitmap.LockBits(new Rectangle(0, 0, bitmap.Width, bitmap.Height), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        byte[] rgba = new byte[bitmap.Width * bitmap.Height * 4];
        try { Marshal.Copy(data.Scan0, rgba, 0, rgba.Length); }
        finally { bitmap.UnlockBits(data); }
        for (int index = 0; index < rgba.Length; index += 4)
        {
            (rgba[index], rgba[index + 2]) = (rgba[index + 2], rgba[index]);
        }

        if (!UpdatePixels(rgba, bitmap.Width, bitmap.Height)) { throw new InvalidOperationException("Overlay position is unavailable."); }
    }

    internal bool UpdatePixels(byte[] rgba, int width, int height)
    {
        // Ignore stale render sizes until the browser receives the completed native resize.
        if (positioning && (resizing || width != Width || height != Height)) { return true; }
        if (height <= 2) { UpdateFrame(null); return true; }
        if (height < 32) { height = 32; Array.Resize(ref rgba, width * height * 4); }
        Size size = new(width, height);
        if (!IsVisibleOnMonitor(new Rectangle(Location, size)))
        {
            // Recover live windows too when a display disappears; retain their chosen size.
            Rectangle area = Screen.FromPoint(Location).WorkingArea;
            Location = new Point(area.Left + 30, area.Top + 30);
        }
        SurfaceUpdate.Premultiply(rgba);
        ClientSize = size;
        surface.Update(Handle, Location, ClientSize, rgba);
        return true;
    }

    protected override void OnHandleCreated(EventArgs args)
    {
        base.OnHandleCreated(args);
        // A cached bitmap must not undo a resize when click-through recreates the handle.
        if (surface.Dimensions == ClientSize) { surface.Present(Handle, Location); }
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            surface.Dispose();
        }
        base.Dispose(disposing);
    }
}
