using System;
using System.Drawing;
using System.Globalization;
using System.Windows.Forms;
using Advanced_Combat_Tracker;
using Microsoft.Web.WebView2.Core;
using Rangbot.Host;
using Timer = System.Windows.Forms.Timer;

namespace Rangbot.ActPlugin;

/// <summary>Connects candidate ACT log records to the local experimental web app.</summary>
internal sealed partial class Host : IActPluginV1, IDisposable
{
    private readonly string directory;
    private readonly GameInputSession gameInput;
    private readonly HostDiagnostics diagnostics;
    private long overlaySequence;
    private long overlayLastUpdate;
    private long? diagnosticFrameSequence;
    private long? overlayExpires;
    private FormActMain? act;
    private Label? counter;
    private OverlayWindow? overlay;
    private Timer? timer;
    private WebViewBridge? webView;
    public Host(string directory)
    {
        this.directory = directory;
        gameInput = new GameInputSession((level, source, code) => diagnostics!.WriteLog(level, source, code));
        diagnostics = new HostDiagnostics(gameInput);
    }

    /// <summary>Registers the ACT callback and a counter in the supplied tab.</summary>
    public void InitPlugin(TabPage pluginScreenSpace, Label pluginStatusText)
    {
        if (act is not null || timer is not null || counter is not null || overlay is not null || webView is not null)
        {
            throw new InvalidOperationException("The ACT plugin is already initialized.");
        }
        try
        {
            act = ActGlobals.oFormActMain ?? throw new InvalidOperationException("ACT is unavailable.");
            // Match Catppuccin Latte in the native counter and while the web tab loads.
            Color tabBackground = Color.FromArgb(0xEF, 0xF1, 0xF5);
            webView = new WebViewBridge(this, directory, tabBackground);
            pluginScreenSpace.Text = "Rangbot";
            pluginScreenSpace.Controls.Add(webView.View);
            counter = new Label
            {
                AutoSize = true,
                Dock = DockStyle.Top,
                BackColor = tabBackground,
                ForeColor = Color.FromArgb(0x4C, 0x4F, 0x69),
                Text = "Waiting for ACT log lines.",
            };
            pluginScreenSpace.Controls.Add(counter);
            overlay = new OverlayWindow();
            overlay.Show();
            timer = new Timer { Interval = 500 };
            timer.Tick += UpdateCounts;
            gameInput.Attach(act);
            timer.Start();
            diagnostics.WriteLog("info", "connection", "ACT_INITIALIZED");
            pluginStatusText.Text = "Rangbot ACT plugin running";
            _ = webView.InitializeAsync(pluginStatusText);
        }
        catch
        {
            Dispose();
            throw;
        }
    }

    /// <summary>Releases ACT subscriptions and UI resources.</summary>
    public void DeInitPlugin()
    {
        Dispose();
    }

    /// <summary>Releases ACT subscriptions and UI resources.</summary>
    public void Dispose()
    {
        gameInput.Dispose();
        act = null;
        diagnostics.Reset();
        if (timer is not null)
        {
            timer.Stop();
            timer.Tick -= UpdateCounts;
            timer.Dispose();
            timer = null;
        }
        if (counter is not null)
        {
            counter.Dispose();
            counter = null;
        }
        if (overlay is not null)
        {
            overlay.Dispose();
            overlay = null;
        }
        diagnostics.ClosePreview();
        if (webView is not null)
        {
            webView.Dispose();
            webView = null;
        }
        GC.SuppressFinalize(this);
    }

    private bool RestorePosition(string value)
    {
        try
        {
            string[] coordinates = value.Split(',');
            return coordinates.Length == 2
                && int.TryParse(coordinates[0], NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out int left)
                && int.TryParse(coordinates[1], NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out int top)
                && overlay is not null && overlay.TryRestorePosition(left, top);
        }
        catch (Exception)
        {
            // An unavailable display must not disconnect the live input stream.
            return false;
        }
    }

    private void ClearOverlay()
    {
        overlayExpires = null;
        overlay?.UpdateFrame(null);
    }

    private bool? ApplyOverlay(string json)
    {
        lock (gameInput.SyncRoot)
        {
            if (gameInput.InputClock is not { } clock || gameInput.InputSource is not { } source)
            {
                ClearOverlay();
                return false;
            }
            long now = clock.ElapsedMilliseconds;
            OverlayMessage? update = OverlayMessage.Parse(json, source, overlaySequence, now, out bool obsolete);
            if (obsolete)
            {
                // Late updates cannot clear or replace the current frame.
                return null;
            }
            if (update is null || update.Sequence > gameInput.LastSentSequence)
            {
                ClearOverlay();
                return false;
            }
            overlaySequence = update.Sequence;
            overlayLastUpdate = now;
            overlayExpires = update.ExpiresMs;
            try
            {
                if (overlay is null)
                {
                    return false;
                }
                if (update.Image is not null)
                {
                    diagnostics.ClosePreview();
                }
                overlay.UpdateFrame(update.Image);
                if (update.Image is not null)
                {
                    diagnosticFrameSequence = update.Sequence;
                }
                return true;
            }
            catch (Exception)
            {
                ClearOverlay();
                return false;
            }
        }
    }

    private void UpdateCounts(object? sender, EventArgs args)
    {
        diagnostics.ExpirePreview();
        gameInput.Poll();
        if (counter is not null)
        {
            (long Live, long Imported, long ZoneNetwork, long CastNetwork, long ZoneParsed, long CastParsed) counts = gameInput.ReadCounts();
            counter.Text = string.Format(CultureInfo.InvariantCulture, "Live: {0}; imported: {1}",
                counts.Live, counts.Imported);
            if (gameInput.InputClock is { } clock && overlayExpires is long expires
                && (clock.ElapsedMilliseconds >= expires || clock.ElapsedMilliseconds - overlayLastUpdate > 3000))
            {
                ClearOverlay();
            }
            try
            {
                if (webView?.Core is CoreWebView2 core)
                {
                    lock (gameInput.SyncRoot)
                    {
                        diagnostics.PostLive(counts, core.PostWebMessageAsJson);
                        gameInput.Drain(item =>
                        {
                            if (item.Kind == "sourceLost")
                            {
                                ClearOverlay();
                                overlaySequence = item.Sequence;
                            }
                            core.PostWebMessageAsJson(item.ToJson());
                        });
                    }
                }
            }
            catch (Exception)
            {
                counter.Text = "WebView2 message failed.";
            }
        }
    }
}
