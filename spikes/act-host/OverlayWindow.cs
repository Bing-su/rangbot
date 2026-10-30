using System.Drawing;
using System.IO;
using System.Windows.Forms;

namespace Cactbot3.ActSpike;

// This window is a host feasibility probe, not the production renderer.
internal sealed class OverlayWindow : Form
{
    private const int TransparentInput = 0x20;
    private const int ToolWindow = 0x80;
    private const int NoActivate = 0x08000000;
    private Image? frame;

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

    protected override CreateParams CreateParams
    {
        get
        {
            CreateParams parameters = base.CreateParams;
            parameters.ExStyle |= TransparentInput | ToolWindow | NoActivate;
            return parameters;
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
