using System;
using System.Diagnostics;
using System.Drawing;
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
    private readonly Stopwatch subscriptionClock = Stopwatch.StartNew();
    private InputBuffer? input;
    private ChatFilter? chatFilter;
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
    private long zoneRevision;
    private long startGeneration;
    private long snapshotRevision;
    private long snapshotNextAttempt;
    private bool initialZoneResolved;
    private Task<string?>? snapshotTask;
    private Task<double?>? proximityTask;
    private long nextProximityAttempt;
    private FfxivProcessSubscription? processSubscription;
    private object? processPlugin;
    private long processSubscriptionRevision;
    private long nextSubscriptionAttempt;
    private bool zoneObserved;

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
        FfxivProcessSubscription? oldSubscription;
        lock (streamGate)
        {
            startGeneration++;
            processSubscriptionRevision++;
            oldSubscription = processSubscription;
            processSubscription = null;
            processPlugin = null;
            zoneObserved = false;
            input = null;
            chatFilter = null;
        }
        oldSubscription?.Dispose();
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
        if (isImport)
        {
            lock (countGate)
            {
                importedLines++;
            }
            return;
        }
        LogShape shape;
        lock (streamGate)
        {
            shape = LogShapeClassifier.Classify(args.logLine, chatFilter);
            if (args.logLine is null || shape == LogShape.NetworkZone || shape == LogShape.ParsedZone)
            {
                zoneRevision++;
            }
            if (shape != LogShape.Other || args.logLine is null)
            {
                try
                {
                    if (args.logLine is null)
                    {
                        input?.AddSourceLost();
                        zoneObserved = false;
                    }
                    else
                    {
                        bool accepted = input?.AddLog(false, args.logLine) == true;
                        if (shape == LogShape.NetworkZone || shape == LogShape.ParsedZone)
                        {
                            zoneObserved = accepted;
                        }
                        else if (!accepted && input is not null)
                        {
                            zoneObserved = false;
                        }
                    }
                }
                catch (Exception)
                {
                    // A stopped heartbeat invalidates the page's session without exposing log content.
                    input = null;
                    chatFilter = null;
                    zoneObserved = false;
                }
            }
        }
        lock (countGate)
        {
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
                        startGeneration++;
                        input = null;
                        chatFilter = null;
                        zoneObserved = false;
                    }
                    ClearOverlay();
                    overlay?.SetPositioning(false);
                    RestrictNavigation(null, args);
                };
                view.CoreWebView2.WebMessageReceived += ReceiveMessage;
                view.CoreWebView2.ProcessFailed += (_, _) =>
                {
                    lock (streamGate)
                    {
                        startGeneration++;
                        input = null;
                        chatFilter = null;
                        zoneObserved = false;
                    }
                    ClearOverlay();
                    overlay?.SetPositioning(false);
                };
                view.CoreWebView2.NewWindowRequested += BlockNewWindow;
                view.CoreWebView2.NavigationCompleted += (_, args) =>
                {
                    if (!args.IsSuccess && !view.IsDisposed && ReferenceEquals(view, webView) && !status.IsDisposed)
                    {
                        status.Text = "WebView2 navigation failed: " + args.WebErrorStatus;
                    }
                };
                view.Source = new Uri("https://cactbot3.example/index.html?auto=1");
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
            const string scalePrefix = "cactbot3:scale:";
            if (message.StartsWith(scalePrefix, StringComparison.Ordinal))
            {
                bool ok = overlay is not null && overlay.TrySetScale(message.Substring(scalePrefix.Length));
                core.PostWebMessageAsJson(ok ? "{\"kind\":\"scaleStatus\",\"ok\":true}" : "{\"kind\":\"scaleStatus\",\"ok\":false}");
                return;
            }
            const string restorePrefix = "cactbot3:position:set:";
            if (message.StartsWith(restorePrefix, StringComparison.Ordinal))
            {
                bool ok = RestorePosition(message.Substring(restorePrefix.Length));
                core.PostWebMessageAsJson(ok ? "{\"kind\":\"positionRestore\",\"ok\":true}" : "{\"kind\":\"positionRestore\",\"ok\":false}");
                return;
            }
            if (message == "cactbot3:position:on" || message == "cactbot3:position:off")
            {
                bool enabled = message == "cactbot3:position:on";
                overlay?.SetPositioning(enabled);
                if (!enabled && overlay is not null)
                {
                    Point position = overlay.Location;
                    core.PostWebMessageAsJson(OverlayPosition.ToStatusJson(position.X, position.Y));
                }
                else
                {
                    core.PostWebMessageAsJson(enabled ? "{\"kind\":\"positionStatus\",\"enabled\":true}" : "{\"kind\":\"positionStatus\",\"enabled\":false}");
                }
                return;
            }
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
            const string proximityPrefix = "cactbot3:proximity:";
            if (message.StartsWith(proximityPrefix, StringComparison.Ordinal))
            {
                ProximityRequest? request = ProximityRequest.Parse(message.Substring(proximityPrefix.Length));
                if (request is not null)
                {
                    _ = QueryProximityAsync(request);
                }
                return;
            }
            const string startPrefix = "cactbot3:start:";
            if (!message.StartsWith(startPrefix, StringComparison.Ordinal))
            {
                return;
            }
            ChatFilter? nextFilter = ChatFilter.Parse(message.Substring(startPrefix.Length));
            if (nextFilter is null)
            {
                lock (streamGate)
                {
                    startGeneration++;
                    input = null;
                    chatFilter = null;
                    zoneObserved = false;
                }
                ClearOverlay();
                core.PostWebMessageAsJson("{\"kind\":\"inputConfigError\"}");
                return;
            }
            string sourceId = Guid.NewGuid().ToString("N", CultureInfo.InvariantCulture);
            Stopwatch clock = Stopwatch.StartNew();
            ClearOverlay();
            lock (streamGate)
            {
                startGeneration++;
                snapshotRevision = zoneRevision;
                snapshotNextAttempt = 0;
                initialZoneResolved = false;
                zoneObserved = false;
                nextProximityAttempt = 0;
                input = null;
                chatFilter = nextFilter;
                core.PostWebMessageAsJson("{\"kind\":\"inputStarted\",\"sourceId\":\"" + sourceId + "\"}");
                input = new InputBuffer(sourceId, 2048, 16384, () => clock.ElapsedMilliseconds);
                inputClock = clock;
                inputSource = sourceId;
                overlaySequence = 0;
                lastSentSequence = 0;
            }
            CheckProcessSubscription();
            TryInitialZone();
        }
        catch (ArgumentException)
        {
            // Ignore messages that are not strings.
        }
        catch (Exception)
        {
            lock (streamGate)
            {
                startGeneration++;
                input = null;
                chatFilter = null;
                zoneObserved = false;
            }
        }
    }

    private void TryInitialZone()
    {
        long generation;
        long revision;
        lock (streamGate)
        {
            if (input is null || inputClock is null || input.HasLostInput || initialZoneResolved
                || snapshotRevision != zoneRevision || inputClock.ElapsedMilliseconds < snapshotNextAttempt)
            {
                return;
            }
            snapshotNextAttempt = inputClock.ElapsedMilliseconds + 1000;
            generation = startGeneration;
            revision = snapshotRevision;
        }
        _ = AddInitialZoneAsync(generation, revision);
    }

    private async Task AddInitialZoneAsync(long generation, long revision)
    {
        try
        {
            if ((snapshotTask is not null && !snapshotTask.IsCompleted)
                || (proximityTask is not null && !proximityTask.IsCompleted))
            {
                return;
            }
            object? plugin = FindFfxivPlugin();
            if (plugin is null)
            {
                return;
            }
            Task<string?> task = Task.Run(() => FfxivSnapshot.TryGetTerritory(plugin));
            lock (streamGate)
            {
                snapshotTask = task;
            }
            if (await Task.WhenAny(task, Task.Delay(500)) != task)
            {
                return;
            }
            string? zone = await task;
            lock (streamGate)
            {
                if (zone is not null && generation == startGeneration && revision == zoneRevision
                    && ReferenceEquals(snapshotTask, task) && !initialZoneResolved
                    && input is not null && !input.HasLostInput)
                {
                    input.AddZoneSnapshot(zone);
                    initialZoneResolved = true;
                    zoneObserved = !input.HasLostInput;
                }
            }
        }
        catch (Exception)
        {
            // A failed optional snapshot leaves normal ACT log input running.
        }
    }

    private object? FindFfxivPlugin()
    {
        object? plugin = null;
        if (act is not null)
        {
            foreach (ActPluginData entry in act.ActPlugins)
            {
                if (entry.pluginObj is not null && entry.pluginFile is not null
                    && entry.pluginFile.Name.StartsWith("FFXIV_ACT_Plugin", StringComparison.OrdinalIgnoreCase))
                {
                    if (plugin is not null)
                    {
                        return null;
                    }
                    plugin = entry.pluginObj;
                }
            }
        }
        return plugin;
    }

    private void CheckProcessSubscription()
    {
        try
        {
            object? plugin = FindFfxivPlugin();
            FfxivProcessSubscription? previous = null;
            lock (streamGate)
            {
                if (processPlugin is not null && !ReferenceEquals(plugin, processPlugin))
                {
                    processSubscriptionRevision++;
                    previous = processSubscription;
                    processSubscription = null;
                    processPlugin = null;
                    InvalidateGameSource();
                }
            }
            previous?.Dispose();
            if (plugin is null || processSubscription is not null || subscriptionClock.ElapsedMilliseconds < nextSubscriptionAttempt)
            {
                return;
            }
            nextSubscriptionAttempt = subscriptionClock.ElapsedMilliseconds + 1000;
            long revision;
            lock (streamGate)
            {
                revision = ++processSubscriptionRevision;
            }
            FfxivProcessSubscription? created = FfxivProcessSubscription.TryCreate(plugin, _ => OnGameProcessChanged(revision));
            lock (streamGate)
            {
                if (created is not null && revision == processSubscriptionRevision)
                {
                    processPlugin = plugin;
                    processSubscription = created;
                    return;
                }
            }
            created?.Dispose();
        }
        catch (Exception)
        {
            // Missing process notifications leave the normal log stream available.
        }
    }

    private void OnGameProcessChanged(long revision)
    {
        lock (streamGate)
        {
            if (revision == processSubscriptionRevision)
            {
                InvalidateGameSource();
            }
        }
    }

    private void InvalidateGameSource()
    {
        zoneRevision++;
        if (!zoneObserved && input is not null && !input.HasLostInput && !initialZoneResolved)
        {
            // A game starting before the first zone should allow a fresh initial query.
            snapshotRevision = zoneRevision;
        }
        if (zoneObserved)
        {
            try
            {
                input?.AddSourceLost();
            }
            catch (Exception)
            {
                input = null;
                chatFilter = null;
            }
            zoneObserved = false;
        }
    }

    private async Task QueryProximityAsync(ProximityRequest request)
    {
        try
        {
            InputBuffer captured;
            long generation;
            long revision;
            long lossRevision;
            lock (streamGate)
            {
                if (input is null || inputClock is null || request.SourceId != inputSource
                    || request.WatchId > lastSentSequence + 1 || inputClock.ElapsedMilliseconds < nextProximityAttempt
                    || (proximityTask is not null && !proximityTask.IsCompleted)
                    || (snapshotTask is not null && !snapshotTask.IsCompleted))
                {
                    return;
                }
                nextProximityAttempt = inputClock.ElapsedMilliseconds + 1000;
                captured = input;
                generation = startGeneration;
                revision = zoneRevision;
                lossRevision = captured.LossRevision;
            }
            object? plugin = FindFfxivPlugin();
            if (plugin is null)
            {
                return;
            }
            Task<double?> task = Task.Run(() => FfxivProximity.TryGetDistance(plugin, request.TargetName, request.ZoneId));
            lock (streamGate)
            {
                proximityTask = task;
            }
            if (await Task.WhenAny(task, Task.Delay(500)) != task)
            {
                return;
            }
            double? distance = await task;
            lock (streamGate)
            {
                if (distance is double value && generation == startGeneration && revision == zoneRevision
                    && ReferenceEquals(input, captured) && ReferenceEquals(proximityTask, task)
                    && captured.LossRevision == lossRevision)
                {
                    captured.AddProximity(request.WatchId, value);
                }
            }
        }
        catch (Exception)
        {
            // Unavailable combatant data must not interrupt the input stream.
        }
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
        CheckProcessSubscription();
        TryInitialZone();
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
