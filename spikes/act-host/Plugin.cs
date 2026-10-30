using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Threading.Tasks;
using System.Windows.Forms;
using Advanced_Combat_Tracker;
using Cactbot3.Host;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using Timer = System.Windows.Forms.Timer;

namespace Cactbot3.ActSpike;

/// <summary>Connects candidate ACT log records to the local experimental web app.</summary>
internal sealed class Host : IActPluginV1, IDisposable
{
    private readonly string directory;
    private readonly object countGate = new();
    private readonly object streamGate = new();
    private InputBuffer? input;
    private Stopwatch? inputClock;
    private string? inputSource;
    private long overlaySequence;
    private long lastSentSequence;
    private long overlayLastUpdate;
    private long? overlayExpires;
    private FormActMain? act;
    private Label? counter;
    private OverlayWindow? overlay;
    private Timer? timer;
    private WebView2? webView;
    private long liveLines;
    private long importedLines;
    private long networkZone;
    private long networkCast;
    private long parsedZone;
    private long parsedCast;

    public Host(string directory)
    {
        this.directory = directory;
    }

    /// <summary>Registers the ACT callback and a counter in the supplied tab.</summary>
    public void InitPlugin(TabPage pluginScreenSpace, Label pluginStatusText)
    {
        if (act is not null || timer is not null || counter is not null || overlay is not null || webView is not null)
        {
            throw new InvalidOperationException("The host spike is already initialized.");
        }
        try
        {
            lock (countGate)
            {
                liveLines = 0;
                importedLines = 0;
                networkZone = 0;
                networkCast = 0;
                parsedZone = 0;
                parsedCast = 0;
            }
            act = ActGlobals.oFormActMain ?? throw new InvalidOperationException("ACT is unavailable.");
            webView = new WebView2 { Dock = DockStyle.Fill };
            pluginScreenSpace.Controls.Add(webView);
            counter = new Label { AutoSize = true, Dock = DockStyle.Top, Text = "Waiting for ACT log lines." };
            pluginScreenSpace.Controls.Add(counter);
            overlay = new OverlayWindow();
            overlay.Show();
            timer = new Timer { Interval = 500 };
            timer.Tick += UpdateCounts;
            act.OnLogLineRead += CountLine;
            timer.Start();
            pluginStatusText.Text = "cactbot3 host spike running";
            _ = InitializeWebViewAsync(webView, pluginStatusText);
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
        lock (streamGate)
        {
            input = null;
        }
        if (act is not null)
        {
            act.OnLogLineRead -= CountLine;
            act = null;
        }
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
        if (webView is not null)
        {
            webView.Dispose();
            webView = null;
        }
        GC.SuppressFinalize(this);
    }

    private void CountLine(bool isImport, LogLineEventArgs args)
    {
        LogShape shape = LogShapeClassifier.Classify(args.logLine);
        lock (countGate)
        {
            if (isImport)
            {
                importedLines++;
                return;
            }
            liveLines++;
            switch (shape)
            {
                case LogShape.NetworkZone:
                    networkZone++;
                    break;
                case LogShape.NetworkCast:
                    networkCast++;
                    break;
                case LogShape.ParsedZone:
                    parsedZone++;
                    break;
                case LogShape.ParsedCast:
                    parsedCast++;
                    break;
                default:
                    break;
            }
        }
        if (shape != LogShape.Other || args.logLine is null)
        {
            lock (streamGate)
            {
                try
                {
                    if (args.logLine is null)
                    {
                        input?.AddSourceLost();
                    }
                    else
                    {
                        input?.AddLog(isImport, args.logLine);
                    }
                }
                catch (Exception)
                {
                    // A stopped heartbeat invalidates the page's session without exposing log content.
                    input = null;
                }
            }
        }
    }

    private async Task InitializeWebViewAsync(WebView2 view, Label status)
    {
        try
        {
            await view.EnsureCoreWebView2Async();
            if (!view.IsDisposed && ReferenceEquals(view, webView))
            {
                string webDirectory = Path.Combine(directory, "web");
                if (!File.Exists(Path.Combine(webDirectory, "index.html")))
                {
                    throw new FileNotFoundException("The bundled web app is missing.");
                }
                view.CoreWebView2.SetVirtualHostNameToFolderMapping("cactbot3.example", webDirectory, CoreWebView2HostResourceAccessKind.Deny);
                view.CoreWebView2.NavigationStarting += (_, args) =>
                {
                    lock (streamGate)
                    {
                        input = null;
                    }
                    ClearOverlay();
                    RestrictNavigation(null, args);
                };
                view.CoreWebView2.WebMessageReceived += ReceiveMessage;
                view.CoreWebView2.ProcessFailed += (_, _) =>
                {
                    lock (streamGate)
                    {
                        input = null;
                    }
                    ClearOverlay();
                };
                view.CoreWebView2.NewWindowRequested += BlockNewWindow;
                view.CoreWebView2.NavigationCompleted += (_, args) =>
                {
                    if (!args.IsSuccess && !view.IsDisposed && ReferenceEquals(view, webView) && !status.IsDisposed)
                    {
                        status.Text = "WebView2 navigation failed: " + args.WebErrorStatus;
                    }
                };
                view.Source = new Uri("https://cactbot3.example/index.html?test=1");
            }
        }
        catch (Exception error)
        {
            if (!view.IsDisposed && ReferenceEquals(view, webView) && !status.IsDisposed)
            {
                status.Text = "WebView2 initialization failed: " + error.Message;
            }
        }
    }

    private void ReceiveMessage(object? sender, CoreWebView2WebMessageReceivedEventArgs args)
    {
        if (sender is not CoreWebView2 core || !Uri.TryCreate(args.Source, UriKind.Absolute, out Uri? uri)
            || uri.Scheme != Uri.UriSchemeHttps || !uri.IsDefaultPort
            || !string.Equals(uri.Host, "cactbot3.example", StringComparison.OrdinalIgnoreCase))
        {
            return;
        }
        try
        {
            string message = args.TryGetWebMessageAsString();
            if (message.StartsWith("cactbot3:overlay:", StringComparison.Ordinal))
            {
                bool applied = ApplyOverlay(message.Substring("cactbot3:overlay:".Length));
                core.PostWebMessageAsJson(applied ? "{\"kind\":\"overlayStatus\",\"ok\":true}" : "{\"kind\":\"overlayStatus\",\"ok\":false}");
                return;
            }
            if (message == "cactbot3:clear")
            {
                ClearOverlay();
                return;
            }
            if (message != "cactbot3:start")
            {
                return;
            }
            string sourceId = Guid.NewGuid().ToString("N", CultureInfo.InvariantCulture);
            Stopwatch clock = Stopwatch.StartNew();
            ClearOverlay();
            lock (streamGate)
            {
                input = null;
                core.PostWebMessageAsJson("{\"kind\":\"inputStarted\",\"sourceId\":\"" + sourceId + "\"}");
                input = new InputBuffer(sourceId, 2048, 16384, () => clock.ElapsedMilliseconds);
                inputClock = clock;
                inputSource = sourceId;
                overlaySequence = 0;
                lastSentSequence = 0;
            }
        }
        catch (ArgumentException)
        {
            // Ignore messages that are not strings.
        }
        catch (Exception)
        {
            lock (streamGate)
            {
                input = null;
            }
        }
    }

    private void ClearOverlay()
    {
        overlayExpires = null;
        overlay?.UpdateFrame(null);
    }

    private bool ApplyOverlay(string json)
    {
        lock (streamGate)
        {
            if (input is null || inputClock is null || inputSource is null)
            {
                ClearOverlay();
                return false;
            }
            long now = inputClock.ElapsedMilliseconds;
            OverlayMessage? update = OverlayMessage.Parse(json, inputSource, overlaySequence, now);
            if (update is null || update.Sequence > lastSentSequence)
            {
                ClearOverlay();
                return false;
            }
            overlaySequence = update.Sequence;
            overlayLastUpdate = now;
            overlayExpires = update.ExpiresMs;
            try
            {
                overlay?.UpdateFrame(update.Image);
                return true;
            }
            catch (Exception)
            {
                ClearOverlay();
                return false;
            }
        }
    }

    private static void RestrictNavigation(object? sender, CoreWebView2NavigationStartingEventArgs args)
    {
        if (!Uri.TryCreate(args.Uri, UriKind.Absolute, out Uri? uri)
            || uri.Scheme != Uri.UriSchemeHttps
            || !uri.IsDefaultPort
            || !string.Equals(uri.Host, "cactbot3.example", StringComparison.OrdinalIgnoreCase))
        {
            args.Cancel = true;
        }
    }

    private static void BlockNewWindow(object? sender, CoreWebView2NewWindowRequestedEventArgs args)
    {
        args.Handled = true;
    }

    private void UpdateCounts(object? sender, EventArgs args)
    {
        if (counter is not null)
        {
            long live;
            long imported;
            long zoneNetwork;
            long castNetwork;
            long zoneParsed;
            long castParsed;
            lock (countGate)
            {
                live = liveLines;
                imported = importedLines;
                zoneNetwork = networkZone;
                castNetwork = networkCast;
                zoneParsed = parsedZone;
                castParsed = parsedCast;
            }
            counter.Text = string.Format(CultureInfo.InvariantCulture, "Live: {0}; imported: {1}",
                live, imported);
            if (inputClock is not null && overlayExpires is long expires
                && (inputClock.ElapsedMilliseconds >= expires || inputClock.ElapsedMilliseconds - overlayLastUpdate > 3000))
            {
                ClearOverlay();
            }
            try
            {
                if (webView?.CoreWebView2 is CoreWebView2 core)
                {
                    core.PostWebMessageAsJson(SpikeCounts.ToJson(live, imported, zoneNetwork, castNetwork, zoneParsed, castParsed));
                    lock (streamGate)
                    {
                        if (input is not null)
                        {
                            input.AddTick();
                            foreach (InputEvent item in input.Drain())
                            {
                                try
                                {
                                    if (item.Kind == "sourceLost")
                                    {
                                        ClearOverlay();
                                        overlaySequence = item.Sequence;
                                    }
                                    core.PostWebMessageAsJson(item.ToJson());
                                    lastSentSequence = item.Sequence;
                                }
                                catch
                                {
                                    input.AddSourceLost();
                                    throw;
                                }
                            }
                        }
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
