using System;
using System.Drawing;
using System.IO;
using System.Windows.Forms;
using Rangbot.Host;

namespace Rangbot.ActPlugin;

// This window is a host feasibility probe, not the production renderer.
internal sealed class OverlayWindow : Form
{
    private const int TransparentInput = 0x20;
    private const int ToolWindow = 0x80;
    private const int NoActivate = 0x08000000;
    private Image? frame;
    private bool positioning;
    private Point positionBeforeMove;

    public OverlayWindow()
    {
        BackColor = Color.Magenta;
        TransparencyKey = Color.Magenta;
        FormBorderStyle = FormBorderStyle.None;
        ShowInTaskbar = false;
        TopMost = true;
        StartPosition = FormStartPosition.Manual;
        Location = new Point(30, 30);
        ClientSize = new Size(380, 440);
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
            parameters.ExStyle |= ToolWindow | NoActivate;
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
            SetPositioning(false);
        }
    }

    public bool TryRestorePosition(int left, int top)
    {
        if (positioning)
        {
            return false;
        }
        Rectangle candidate = new(left, top, Width, Height);
        if (!IsVisibleOnMonitor(candidate))
        {
            return false;
        }
        Location = candidate.Location;
        return true;
    }

    public bool TrySetScale(string value)
    {
        try
        {
            if (!OverlayScale.TryGetSize(value, out Size size))
            {
                return false;
            }
            Rectangle candidate = new(Location, size);
            if (!IsVisibleOnMonitor(candidate))
            {
                return false;
            }
            ClientSize = size;
            Invalidate();
            return true;
        }
        catch (Exception)
        {
            // Screen changes must not disconnect the input stream.
            return false;
        }
    }

    protected override void WndProc(ref Message message)
    {
        base.WndProc(ref message);
        if (positioning && message.Msg == 0x84 && message.Result == (IntPtr)1)
        {
            // Treat the visible positioning surface as a title bar so Windows handles dragging.
            message.Result = (IntPtr)2;
        }
    }

    public void UpdateFrame(byte[]? png)
    {
        Image? next = null;
        if (png is not null)
        {
            using MemoryStream stream = new(png);
            using Image decoded = Image.FromStream(stream);
            next = new Bitmap(decoded);
        }
        Image? previous = frame;
        frame = next;
        previous?.Dispose();
        Invalidate();
    }

    protected override void OnPaint(PaintEventArgs args)
    {
        base.OnPaint(args);
        if (positioning)
        {
            args.Graphics.FillRectangle(Brushes.LightGray, ClientRectangle);
        }
        if (frame is not null)
        {
            args.Graphics.DrawImage(frame, ClientRectangle);
        }
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            frame?.Dispose();
            frame = null;
        }
        base.Dispose(disposing);
    }
}
