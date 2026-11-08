using System;
using System.Drawing;
using System.Windows.Forms;
using Advanced_Combat_Tracker;
using Microsoft.Web.WebView2.Core;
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
    private Label? pluginStatus;
    private OverlayWindow? overlay;
    private OverlayWindow? alertsOverlay;
    private Timer? timer;
    private WebViewBridge? webView;
    private InputDelivery? inputDelivery;
    public Host(string directory)
    {
        this.directory = directory;
        gameInput = new GameInputSession((level, source, code) => diagnostics!.WriteLog(level, source, code));
        diagnostics = new HostDiagnostics(gameInput);
    }

    /// <summary>Hosts the settings UI and registers ACT input in the supplied tab.</summary>
    public void InitPlugin(TabPage pluginScreenSpace, Label pluginStatusText)
    {
        if (act is not null || timer is not null || overlay is not null || webView is not null)
        {
            throw new InvalidOperationException("The ACT plugin is already initialized.");
        }
        try
        {
            act = ActGlobals.oFormActMain ?? throw new InvalidOperationException("ACT is unavailable.");
            pluginStatus = pluginStatusText;
            // Match the light settings surface while the web tab loads.
            Color tabBackground = Color.FromArgb(0xEF, 0xF1, 0xF5);
            webView = new WebViewBridge(this, directory, tabBackground);
            WebViewBridge bridge = webView;
            inputDelivery = new InputDelivery(action => bridge.View.BeginInvoke(action), () => PostInput(heartbeat: false));
            gameInput.InputAvailable = inputDelivery.Request;
            pluginScreenSpace.Text = "Rangbot";
            pluginScreenSpace.Controls.Add(webView.View);
            overlay = new OverlayWindow();
            alertsOverlay = new OverlayWindow(560) { Location = new Point(430, 30) };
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
        inputDelivery?.Dispose();
        inputDelivery = null;
        gameInput.InputAvailable = null;
        gameInput.Dispose();
        act = null;
        pluginStatus = null;
        diagnostics.Reset();
        if (timer is not null)
        {
            timer.Stop();
            timer.Tick -= UpdateCounts;
            timer.Dispose();
            timer = null;
        }
        if (overlay is not null)
        {
            overlay.Dispose();
            overlay = null;
        }
        alertsOverlay?.Dispose();
        alertsOverlay = null;
        diagnostics.ClosePreview();
        if (webView is not null)
        {
            webView.Dispose();
            webView = null;
        }
        GC.SuppressFinalize(this);
    }

    private void ClearOverlay(bool force = false)
    {
        overlayExpires = null;
        if (force || webView?.IsPreviewing("timeline") != true) { overlay?.UpdateFrame(null); }
        if (force || webView?.IsPreviewing("alerts") != true) { alertsOverlay?.UpdateFrame(null); }
    }

    private void UpdateCounts(object? sender, EventArgs args)
    {
        diagnostics.ExpirePreview();
        webView?.ExpireSurfacePreviews();
        gameInput.Poll();
        if (webView is not null)
        {
            (long Live, long Imported, long ZoneNetwork, long CastNetwork, long ZoneParsed, long CastParsed) counts = gameInput.ReadCounts();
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
                    }
                }
            }
            catch (Exception)
            {
                ReportMessageFailure();
            }
        }
        PostInput(heartbeat: true);
    }

    private void PostInput(bool heartbeat)
    {
        try
        {
            if (webView?.Core is not CoreWebView2 core) { return; }
            lock (gameInput.SyncRoot)
            {
                gameInput.Drain(item =>
                {
                    if (item.Kind == "sourceLost")
                    {
                        ClearOverlay();
                        overlaySequence = item.Sequence;
                    }
                    core.PostWebMessageAsJson(item.ToJson());
                }, heartbeat);
            }
        }
        catch (Exception) { ReportMessageFailure(); }
    }

    private void ReportMessageFailure()
    {
        // A broken WebView cannot show its own error, so also report it through ACT.
        if (pluginStatus is not null) { pluginStatus.Text = "Rangbot WebView2 message failed."; }
        diagnostics.WriteLog("error", "connection", "WEBVIEW_MESSAGE_FAILED");
    }
}
