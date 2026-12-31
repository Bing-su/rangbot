using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using Rangbot.Host;

namespace Rangbot.ActPlugin;

internal sealed partial class Host
{
    private static string? loaderFolder;

    // ACT can load the merged plugin from bytes. The SDK accepts a loader path
    // only before its first use, and ACT can re-enable this plugin in the same process.
    private static void ConfigureWebViewLoader(string directory, Architecture architecture)
    {
        string runtime = architecture switch
        {
            Architecture.X64 => "win-x64",
            Architecture.X86 => "win-x86",
            Architecture.Arm64 => "win-arm64",
            _ => throw new PlatformNotSupportedException("Unsupported ACT process architecture."),
        };
        string folder = Path.Combine(directory, "runtimes", runtime, "native");
        if (loaderFolder is not null)
        {
            if (!string.Equals(loaderFolder, folder, StringComparison.OrdinalIgnoreCase))
            {
                throw new InvalidOperationException("Restart ACT after moving the Rangbot installation.");
            }
            return;
        }
        string path = Path.Combine(folder, "WebView2Loader.dll");
        if (!File.Exists(path))
        {
            throw new FileNotFoundException("Extract the complete Rangbot package including runtimes.", path);
        }
        CoreWebView2Environment.SetLoaderDllFolderPath(folder);
        loaderFolder = folder;
    }

    private sealed class WebViewBridge(Host host, string directory, Color background) : IDisposable
    {
        private readonly WebView2 view = new() { Dock = DockStyle.Fill, DefaultBackgroundColor = background };
        private readonly Dictionary<string, CoreWebView2SharedBuffer> buffers = new(StringComparer.Ordinal);
        private readonly Dictionary<string, long> presentedFrames = new(StringComparer.Ordinal);
        private readonly Dictionary<string, byte[]> pixelCopies = new(StringComparer.Ordinal);
        private readonly Dictionary<string, long> previewExpirations = new(StringComparer.Ordinal);
        private readonly HashSet<string> unavailablePositions = new(StringComparer.Ordinal);
        private GameInputSession gameInput => host.gameInput;
        private HostDiagnostics diagnostics => host.diagnostics;

        internal Control View => view;
        internal CoreWebView2? Core => view.CoreWebView2;
        internal bool IsPreviewing(string surface) => (surface == "timeline" ? host.overlay : host.alertsOverlay)?.IsPositioning == true
            || (previewExpirations.TryGetValue(surface, out long expires) && expires > gameInput.Clock.ElapsedMilliseconds);

        internal void ExpireSurfacePreviews()
        {
            foreach (string surface in new[] { "timeline", "alerts" })
            {
                if (previewExpirations.TryGetValue(surface, out long expires) && expires <= gameInput.Clock.ElapsedMilliseconds)
                {
                    previewExpirations.Remove(surface);
                    OverlayWindow? target = surface == "timeline" ? host.overlay : host.alertsOverlay;
                    if (target?.IsPositioning != true) { target?.ClearFrame(); }
                }
            }
        }

        public void Dispose()
        {
            ReleaseSurfaces();
            view.Dispose();
        }

        private void ReleaseBuffer(CoreWebView2SharedBuffer buffer)
        {
            try { buffer.Dispose(); }
            catch (Exception) { diagnostics.WriteLog("error", "overlay", "SURFACE_RELEASE_FAILED"); }
        }

        private void ReleaseSurfaces()
        {
            foreach (CoreWebView2SharedBuffer buffer in buffers.Values)
            {
                ReleaseBuffer(buffer);
            }
            buffers.Clear();
            presentedFrames.Clear();
            pixelCopies.Clear();
            unavailablePositions.Clear();
        }

        private void ConnectSurfaces(CoreWebView2 core)
        {
            ReleaseSurfaces();
            foreach (string surface in new[] { "timeline", "alerts", "diagnostic" })
            {
                try
                {
                    CoreWebView2SharedBuffer buffer = core.Environment.CreateSharedBuffer(SurfaceUpdate.Capacity);
                    buffers.Add(surface, buffer);
                    core.PostSharedBufferToScript(buffer, CoreWebView2SharedBufferAccess.ReadWrite,
                        JsonSerializer.Serialize(new { kind = "overlayBuffer", surface, capacity = SurfaceUpdate.Capacity }));
                }
                catch (Exception) when (surface == "diagnostic")
                {
                    if (buffers.TryGetValue(surface, out CoreWebView2SharedBuffer? buffer))
                    {
                        buffers.Remove(surface);
                        ReleaseBuffer(buffer);
                    }
                    diagnostics.WriteLog("error", "overlay", "DIAGNOSTIC_SURFACE_CONNECT_FAILED");
                }
            }
        }

        private void PresentSurface(CoreWebView2 core, string json)
        {
            SurfaceUpdate? update = SurfaceUpdate.Parse(json);
            if (update is null) { host.ClearOverlay(); return; }
            bool ok = update.Diagnostic;
            string? diagnostic = update.Diagnostic ? "unavailable" : null;
            try
            {
                lock (gameInput.SyncRoot)
                {
                    OverlayWindow? target = update.Surface == "alerts" ? host.alertsOverlay : host.overlay;
                    if (target is null || target.IsDisposed || !buffers.TryGetValue(update.Surface, out CoreWebView2SharedBuffer? buffer))
                    {
                        return;
                    }

                    presentedFrames.TryGetValue(update.Surface, out long previous);
                    if (update.FrameId <= previous)
                    {
                        ok = true;
                        return;
                    }

                    if (update.Diagnostic)
                    {
                        if (!target.IsHandleCreated || host.overlayExpires is not null
                            || IsPreviewing("timeline") || IsPreviewing("alerts"))
                        {
                            return;
                        }
                    }
                    else if (update.Preview)
                    {
                        if (!IsPreviewing(update.Surface))
                        {
                            ok = true;
                            return;
                        }
                    }
                    else
                    {
                        if (gameInput.InputClock is not { } clock)
                        {
                            ok = true;
                            return;
                        }

                        bool? permitted = update.CanPresent(gameInput.InputSource, host.overlaySequence, gameInput.LastSentSequence, previous, clock.ElapsedMilliseconds);
                        if (permitted is null) { ok = true; return; }
                        if (!permitted.Value)
                        {
                            target.ClearFrame();
                            return;
                        }

                        if (IsPreviewing(update.Surface)) { ok = true; return; }
                        host.overlaySequence = update.Sequence;
                        host.overlayLastUpdate = clock.ElapsedMilliseconds;
                        host.overlayExpires = update.ExpiresMs;
                        host.diagnosticFrameSequence = update.Sequence;
                    }
                    int length = update.Width * update.Height * 4;
                    if (!pixelCopies.TryGetValue(update.Surface, out byte[]? pixels) || pixels.Length != length)
                    {
                        pixels = new byte[length];
                        pixelCopies[update.Surface] = pixels;
                    }
                    Marshal.Copy(buffer.Buffer, pixels, 0, pixels.Length);
                    if (update.Diagnostic)
                    {
                        diagnostics.ShowPreview(target, pixels, update.Width, update.Height);
                        diagnostic = "displayed";
                    }
                    else
                    {
                        bool available = target.UpdatePixels(pixels, update.Width, update.Height);
                        if (!update.IsClear)
                        {
                            if (available) { diagnostics.ClosePreview(); }
                            ReportPositionAvailability(core, update.Surface, available);
                        }
                    }
                    presentedFrames[update.Surface] = update.FrameId;
                    ok = true;
                }
            }
            catch (Exception)
            {
                if (update.Diagnostic) { diagnostic = "failed"; }
                else { host.ClearOverlay(); }
                diagnostics.WriteLog("error", "overlay", "SURFACE_PRESENT_FAILED");
            }
            finally
            {
                // Acknowledge after copying so the producer cannot overwrite pixels being read.
                try
                {
                    core.PostWebMessageAsJson(JsonSerializer.Serialize(new { kind = "surfacePresented", surface = update.Surface, frameId = update.FrameId, ok, diagnostic }));
                }
                catch (Exception) when (update.Diagnostic)
                {
                    diagnostics.WriteLog("error", "overlay", "DIAGNOSTIC_SURFACE_ACK_FAILED");
                }
            }
        }

        private void ReportPositionAvailability(CoreWebView2 core, string surface, bool available)
        {
            bool changed = available ? unavailablePositions.Remove(surface) : unavailablePositions.Add(surface);
            if (!changed) { return; }
            if (!available)
            {
                (surface == "timeline" ? host.overlay : host.alertsOverlay)?.ClearFrame();
                diagnostics.WriteLog("warning", "overlay", "SURFACE_POSITION_UNAVAILABLE");
            }
            PostPositionRestore(core.PostWebMessageAsJson, surface, available);
        }

        internal async Task InitializeAsync(Label status)
        {
            try
            {
                // The game overlay must keep animating when the ACT tab is occluded.
                view.CreationProperties = new CoreWebView2CreationProperties
                {
                    // Keep Rangbot's profile beside the registered plugin, even when ACT byte-loads its DLL.
                    UserDataFolder = Path.Combine(directory, "Rangbot.WebView2"),
                    AdditionalBrowserArguments =
                        "--disable-background-timer-throttling --disable-renderer-backgrounding --disable-backgrounding-occluded-windows" +
                        // Avoid a window class collision with OverlayPlugin's CEF that can terminate ACT when CactbotConfig opens.
                        " --edge-webview-unique-window-class"
                };
                Task browserReady = view.EnsureCoreWebView2Async();
                await Task.WhenAll(browserReady, diagnostics.PrepareAsync());
                if (!view.IsDisposed && ReferenceEquals(this, host.webView))
                {
                    string webDirectory = Path.Combine(directory, "web");
                    if (!File.Exists(Path.Combine(webDirectory, "index.html")))
                    {
                        throw new FileNotFoundException("The bundled web app is missing.");
                    }
                    view.CoreWebView2.SetVirtualHostNameToFolderMapping("rangbot.example", webDirectory, CoreWebView2HostResourceAccessKind.Deny);
                    view.CoreWebView2.NavigationStarting += (_, args) =>
                    {
                        gameInput.DetachPage();
                        diagnostics.ClosePreview();
                        host.ClearOverlay(force: true);
                        previewExpirations.Clear();
                        host.overlay?.CancelPositioning();
                        host.alertsOverlay?.CancelPositioning();
                        RestrictNavigation(null, args);
                    };
                    view.CoreWebView2.WebMessageReceived += ReceiveMessage;
                    view.CoreWebView2.ProcessFailed += (_, _) =>
                    {
                        gameInput.DetachPage();
                        diagnostics.ClosePreview();
                        host.ClearOverlay(force: true);
                        previewExpirations.Clear();
                        host.overlay?.CancelPositioning();
                        host.alertsOverlay?.CancelPositioning();
                    };
                    view.CoreWebView2.NewWindowRequested += BlockNewWindow;
                    view.CoreWebView2.NavigationCompleted += (_, args) =>
                    {
                        if (!args.IsSuccess && !view.IsDisposed && ReferenceEquals(this, host.webView) && !status.IsDisposed)
                        {
                            status.Text = "WebView2 navigation failed: " + args.WebErrorStatus;
                        }
                    };
                    // Prepare native surfaces after the async browser startup, before the page can request live input.
                    host.overlay?.Show();
                    host.alertsOverlay?.Show();
                    view.Source = new Uri("https://rangbot.example/index.html?auto=1");
                }
            }
            catch (Exception error)
            {
                if (!view.IsDisposed && ReferenceEquals(this, host.webView) && !status.IsDisposed)
                {
                    status.Text = "WebView2 initialization failed: " + error.Message;
                }
            }
        }

        private void ReceiveMessage(object? sender, CoreWebView2WebMessageReceivedEventArgs args)
        {
            if (sender is not CoreWebView2 core || !Uri.TryCreate(args.Source, UriKind.Absolute, out Uri? uri)
                || uri.Scheme != Uri.UriSchemeHttps || !uri.IsDefaultPort
                || !string.Equals(uri.Host, "rangbot.example", StringComparison.OrdinalIgnoreCase))
            {
                return;
            }
            try
            {
                string message = args.TryGetWebMessageAsString();
                if (message == "rangbot:surfaces:connect")
                {
                    try { ConnectSurfaces(core); }
                    catch (Exception)
                    {
                        ReleaseSurfaces();
                        host.ClearOverlay(force: true);
                        diagnostics.WriteLog("error", "overlay", "SURFACE_CONNECT_FAILED");
                    }
                    return;
                }
                const string previewPrefix = "rangbot:surface-preview:";
                if (message.StartsWith(previewPrefix, StringComparison.Ordinal))
                {
                    string surface = message.Substring(previewPrefix.Length);
                    bool ok = surface is "timeline" or "alerts";
                    if (ok)
                    {
                        diagnostics.ClosePreview();
                        previewExpirations[surface] = gameInput.Clock.ElapsedMilliseconds + 4000;
                    }
                    core.PostWebMessageAsJson(JsonSerializer.Serialize(new { kind = "surfacePreviewStatus", surface, ok }));
                    return;
                }
                const string surfacePrefix = "rangbot:surface:";
                if (message.StartsWith(surfacePrefix, StringComparison.Ordinal)) { PresentSurface(core, message.Substring(surfacePrefix.Length)); return; }
                const string clearSurfacePrefix = "rangbot:surface-clear:";
                if (message.StartsWith(clearSurfacePrefix, StringComparison.Ordinal))
                {
                    string surface = message.Substring(clearSurfacePrefix.Length);
                    previewExpirations.Remove(surface);
                    if (surface == "timeline") { host.overlay?.ClearFrame(); }
                    if (surface == "alerts") { host.alertsOverlay?.ClearFrame(); }
                    return;
                }
                const string positionPrefix = "rangbot:position:";
                if (message.StartsWith(positionPrefix, StringComparison.Ordinal))
                {
                    string action = message.Substring(positionPrefix.Length);
                    bool alerts = action.StartsWith("alerts:", StringComparison.Ordinal);
                    PositionSurface(alerts ? "alerts" : "timeline", alerts ? action.Substring("alerts:".Length) : action, core.PostWebMessageAsJson);
                    return;
                }
                const string diagnosticsPrefix = "rangbot:diagnostics:";
                if (message.StartsWith(diagnosticsPrefix, StringComparison.Ordinal))
                {
                    diagnostics.Reply(message.Substring(diagnosticsPrefix.Length), host.overlay,
                        host.diagnosticFrameSequence, core.PostWebMessageAsJson);
                    return;
                }
                const string broadcastPrefix = "rangbot:broadcast:";
                if (message.StartsWith(broadcastPrefix, StringComparison.Ordinal))
                {
                    string payload = message.Substring(broadcastPrefix.Length);
                    bool accepted = gameInput.TryBroadcast(payload);
                    core.PostWebMessageAsJson(accepted ? "{\"kind\":\"broadcastStatus\",\"ok\":true}" : "{\"kind\":\"broadcastStatus\",\"ok\":false}");
                    return;
                }
                const string capturePrefix = "rangbot:capture:";
                if (message.StartsWith(capturePrefix, StringComparison.Ordinal))
                {
                    string command = message.Substring(capturePrefix.Length);
                    if (command == "status")
                    {
                        diagnostics.RefreshCapture();
                    }
                    else if (command == "replay")
                    {
                        _ = gameInput.Capture.ReplayAsync(host.act);
                    }
                    else
                    {
                        gameInput.Capture.HandleCommand(command, gameInput.GetCaptureSource, host.act);
                    }
                    return;
                }
                const string scalePrefix = "rangbot:scale:";
                if (message.StartsWith(scalePrefix, StringComparison.Ordinal))
                {
                    bool ok = host.overlay is not null && host.overlay.TrySetScale(message.Substring(scalePrefix.Length));
                    ok = host.alertsOverlay is not null && host.alertsOverlay.TrySetScale(message.Substring(scalePrefix.Length)) && ok;
                    core.PostWebMessageAsJson(ok ? "{\"kind\":\"scaleStatus\",\"ok\":true}" : "{\"kind\":\"scaleStatus\",\"ok\":false}");
                    return;
                }
                if (message == "rangbot:clear")
                {
                    host.ClearOverlay();
                    return;
                }
                const string positionQueryPrefix = "rangbot:query-positions:";
                const string cancelPositionQueryPrefix = "rangbot:cancel-position-query:";
                if (message.StartsWith(cancelPositionQueryPrefix, StringComparison.Ordinal))
                {
                    gameInput.CancelPositionQuery(message.Substring(cancelPositionQueryPrefix.Length));
                    return;
                }
                if (message.StartsWith(positionQueryPrefix, StringComparison.Ordinal))
                {
                    PositionQueryRequest? request = PositionQueryRequest.Parse(message.Substring(positionQueryPrefix.Length));
                    if (request is not null)
                    {
                        _ = gameInput.QueryCombatantsAsync(request);
                    }
                    return;
                }
                const string startPrefix = "rangbot:start:";
                if (!message.StartsWith(startPrefix, StringComparison.Ordinal))
                {
                    return;
                }
                host.ClearOverlay();
                _ = StartPageAsync(core, message.Substring(startPrefix.Length));
            }
            catch (ArgumentException)
            {
                // Ignore messages that are not strings.
            }
            catch (Exception)
            {
                gameInput.DetachPage();
            }
        }

        private async Task StartPageAsync(CoreWebView2 core, string json)
        {
            try
            {
                bool started = await gameInput.StartPageAsync(json, sourceId =>
                {
                    core.PostWebMessageAsJson(InputStarted.ToJson(sourceId, gameInput.ReadLogLanguage()));
                    diagnostics.RefreshLog();
                    diagnostics.RefreshCapture();
                    host.overlaySequence = 0;
                    host.diagnosticFrameSequence = null;
                }, core.PostWebMessageAsJson);
                if (started) { gameInput.PollConnection(); }
            }
            catch (Exception)
            {
                gameInput.DetachPage();
            }
        }

        private static void PostPositionRestore(Action<string> post, string surface, bool ok) =>
            post(JsonSerializer.Serialize(new { kind = "positionRestore", surface, ok }));

        private void PositionSurface(string surface, string action, Action<string> post)
        {
            OverlayWindow? target = surface == "timeline" ? host.overlay : host.alertsOverlay;
            if (action.StartsWith("set:", StringComparison.Ordinal))
            {
                bool ok = target is { IsDisposed: false } && target.TryRestorePosition(action.Substring(4));
                if (ok) { unavailablePositions.Remove(surface); }
                PostPositionRestore(post, surface, ok);
                return;
            }
            if (action is not ("on" or "off" or "cancel"))
            {
                return;
            }
            diagnostics.ClosePreview();
            if (target is null || target.IsDisposed)
            {
                // Complete the pending edit even when the window disappeared before dispatch.
                post(JsonSerializer.Serialize(new { kind = "positionStatus", surface, enabled = false }));
                post("{\"kind\":\"overlayStatus\",\"ok\":false}");
                return;
            }
            bool save = action == "off" && target.IsPositioning;
            target.GeometryChanged = action == "on" ? () => post(JsonSerializer.Serialize(new
            {
                kind = "positionStatus",
                surface,
                enabled = true,
                size = new { width = target.Width, height = target.Height }
            })) : null;
            if (action == "cancel")
            {
                target.CancelPositioning();
            }
            else
            {
                target.SetPositioning(action == "on");
            }
            if (action != "on")
            {
                previewExpirations.Remove(surface);
                target.ClearFrame();
            }

            post(save
                ? JsonSerializer.Serialize(new { kind = "positionStatus", surface, enabled = false, position = new { left = target.Left, top = target.Top }, size = new { width = target.Width, height = target.Height } })
                : JsonSerializer.Serialize(new { kind = "positionStatus", surface, enabled = action == "on", size = new { width = target.Width, height = target.Height } }));
        }

        private static void RestrictNavigation(object? sender, CoreWebView2NavigationStartingEventArgs args)
        {
            if (!Uri.TryCreate(args.Uri, UriKind.Absolute, out Uri? uri)
                || uri.Scheme != Uri.UriSchemeHttps
                || !uri.IsDefaultPort
                || !string.Equals(uri.Host, "rangbot.example", StringComparison.OrdinalIgnoreCase))
            {
                args.Cancel = true;
            }
        }

        private static void BlockNewWindow(object? sender, CoreWebView2NewWindowRequestedEventArgs args)
        {
            args.Handled = true;
        }
    }
}
