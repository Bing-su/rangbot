using System;
using System.Drawing;
using System.IO;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using Rangbot.Host;

namespace Rangbot.ActPlugin;

internal sealed partial class Host
{
    private sealed class WebViewBridge(Host host, string directory, Color background) : IDisposable
    {
        private readonly WebView2 view = new() { Dock = DockStyle.Fill, DefaultBackgroundColor = background };
        private GameInputSession gameInput => host.gameInput;
        private HostDiagnostics diagnostics => host.diagnostics;

        internal Control View => view;
        internal CoreWebView2? Core => view.CoreWebView2;

        public void Dispose() => view.Dispose();

        internal async Task InitializeAsync(Label status)
        {
            try
            {
                await view.EnsureCoreWebView2Async();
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
                        host.ClearOverlay();
                        host.overlay?.CancelPositioning();
                        RestrictNavigation(null, args);
                    };
                    view.CoreWebView2.WebMessageReceived += ReceiveMessage;
                    view.CoreWebView2.ProcessFailed += (_, _) =>
                    {
                        gameInput.DetachPage();
                        host.ClearOverlay();
                        host.overlay?.CancelPositioning();
                    };
                    view.CoreWebView2.NewWindowRequested += BlockNewWindow;
                    view.CoreWebView2.NavigationCompleted += (_, args) =>
                    {
                        if (!args.IsSuccess && !view.IsDisposed && ReferenceEquals(this, host.webView) && !status.IsDisposed)
                        {
                            status.Text = "WebView2 navigation failed: " + args.WebErrorStatus;
                        }
                    };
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
                const string diagnosticsPrefix = "rangbot:diagnostics:";
                if (message.StartsWith(diagnosticsPrefix, StringComparison.Ordinal))
                {
                    diagnostics.Reply(message.Substring(diagnosticsPrefix.Length), host.overlay, host.overlayExpires is not null,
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
                    if (command == "replay")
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
                    core.PostWebMessageAsJson(ok ? "{\"kind\":\"scaleStatus\",\"ok\":true}" : "{\"kind\":\"scaleStatus\",\"ok\":false}");
                    return;
                }
                const string restorePrefix = "rangbot:position:set:";
                if (message.StartsWith(restorePrefix, StringComparison.Ordinal))
                {
                    bool ok = host.RestorePosition(message.Substring(restorePrefix.Length));
                    core.PostWebMessageAsJson(ok ? "{\"kind\":\"positionRestore\",\"ok\":true}" : "{\"kind\":\"positionRestore\",\"ok\":false}");
                    return;
                }
                if (message is "rangbot:position:on" or "rangbot:position:off" or "rangbot:position:cancel")
                {
                    diagnostics.ClosePreview();
                    bool enabled = message == "rangbot:position:on";
                    if (enabled && host.overlay is not { IsDisposed: false })
                    {
                        core.PostWebMessageAsJson("{\"kind\":\"overlayStatus\",\"ok\":false}");
                        return;
                    }
                    bool save = message == "rangbot:position:off" && host.overlay is { IsPositioning: true };
                    if (message == "rangbot:position:cancel")
                    {
                        host.overlay?.CancelPositioning();
                    }
                    else
                    {
                        host.overlay?.SetPositioning(enabled);
                    }
                    if (save && host.overlay is not null)
                    {
                        Point position = host.overlay.Location;
                        core.PostWebMessageAsJson(OverlayPosition.ToStatusJson(position.X, position.Y));
                    }
                    else
                    {
                        core.PostWebMessageAsJson(enabled ? "{\"kind\":\"positionStatus\",\"enabled\":true}" : "{\"kind\":\"positionStatus\",\"enabled\":false}");
                    }
                    return;
                }
                if (message.StartsWith("rangbot:overlay:", StringComparison.Ordinal))
                {
                    if (host.ApplyOverlay(message.Substring("rangbot:overlay:".Length)) is bool applied)
                    {
                        core.PostWebMessageAsJson(applied ? "{\"kind\":\"overlayStatus\",\"ok\":true}" : "{\"kind\":\"overlayStatus\",\"ok\":false}");
                    }
                    return;
                }
                if (message == "rangbot:clear")
                {
                    host.ClearOverlay();
                    return;
                }
                const string positionQueryPrefix = "rangbot:query-positions:";
                if (message.StartsWith(positionQueryPrefix, StringComparison.Ordinal))
                {
                    PositionQueryRequest? request = PositionQueryRequest.Parse(message.Substring(positionQueryPrefix.Length));
                    if (request is not null)
                    {
                        _ = gameInput.QueryCombatantsAsync(request);
                    }
                    return;
                }
                const string proximityPrefix = "rangbot:proximity:";
                if (message.StartsWith(proximityPrefix, StringComparison.Ordinal))
                {
                    ProximityRequest? request = ProximityRequest.Parse(message.Substring(proximityPrefix.Length));
                    if (request is not null)
                    {
                        _ = gameInput.QueryProximityAsync(request);
                    }
                    return;
                }
                const string startPrefix = "rangbot:start:";
                if (!message.StartsWith(startPrefix, StringComparison.Ordinal))
                {
                    return;
                }
                host.ClearOverlay();
                ChatFilter? nextFilter = ChatFilter.Parse(message.Substring(startPrefix.Length));
                if (nextFilter is null)
                {
                    gameInput.DetachPage();
                    core.PostWebMessageAsJson("{\"kind\":\"inputConfigError\"}");
                    return;
                }
                gameInput.StartPage(nextFilter, sourceId =>
                {
                    core.PostWebMessageAsJson("{\"kind\":\"inputStarted\",\"sourceId\":\"" + sourceId + "\"}");
                    diagnostics.RefreshLog();
                    host.overlaySequence = 0;
                    host.diagnosticFrameSequence = null;
                });
                gameInput.PollConnection();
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
