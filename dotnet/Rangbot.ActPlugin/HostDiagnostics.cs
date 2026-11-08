using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text.Json;
using System.Threading.Tasks;
using Advanced_Combat_Tracker;
using Rangbot.Host;

namespace Rangbot.ActPlugin;

// Produces diagnostics and owns the preview without changing the ordered game input.
internal sealed class HostDiagnostics(GameInputSession gameInput)
{
    internal static readonly JsonSerializerOptions DiagnosticsJson = new() { PropertyNamingPolicy = JsonNamingPolicy.CamelCase };
    private readonly Queue<HostLogEntry> pluginLog = new();
    private long nextLogId;
    private long postedLogId;
    private OverlayWindow? diagnosticOverlay;
    private long diagnosticOverlayExpires;
    private bool captureSerializationReady;
    private string? postedCapture;
    private string? postedReplay;

    private sealed class HostLogEntry(long id, long time, string level, string source, string code)
    {
        public long Id { get; } = id;
        public long Time { get; } = time;
        public string Level { get; } = level;
        public string Source { get; } = source;
        public string Code { get; } = code;
    }


    internal void Reset()
    {
        lock (gameInput.SyncRoot)
        {
            pluginLog.Clear();
            RefreshLog();
        }
    }

    internal void RefreshLog() => postedLogId = -1;

    internal void RefreshCapture()
    {
        postedCapture = null;
        postedReplay = null;
    }

    internal async Task PrepareAsync()
    {
        object snapshot;
        lock (gameInput.SyncRoot)
        {
            snapshot = gameInput.ReadCaptureStatus(gameInput.GetPacketProfileStatus());
        }
        // Prime the real capture-status serializer off ACT's UI thread, before the page can start capture.
        await Task.Run(() => JsonSerializer.Serialize(snapshot, DiagnosticsJson));
        captureSerializationReady = true;
    }

    internal void ExpirePreview()
    {
        if (diagnosticOverlay is not null && gameInput.Clock.ElapsedMilliseconds >= diagnosticOverlayExpires)
        {
            ClosePreview();
        }
    }

    internal void PostLive((long Live, long Imported, long ZoneNetwork, long CastNetwork, long ZoneParsed, long CastParsed) counts,
        Action<string> post)
    {
        if (!captureSerializationReady) { return; }
        PacketProfileStatus profile = gameInput.GetPacketProfileStatus();
        post(SpikeCounts.ToJson(counts.Live, counts.Imported, counts.ZoneNetwork, counts.CastNetwork,
            counts.ZoneParsed, counts.CastParsed, profile));
        string capture = JsonSerializer.Serialize(gameInput.ReadCaptureStatus(profile), DiagnosticsJson);
        if (capture != postedCapture)
        {
            post(capture);
            postedCapture = capture;
        }
        string replay = gameInput.Capture.ReplayStatus;
        if (replay != postedReplay)
        {
            post("{\"kind\":\"packetReplayStatus\",\"status\":\"" + replay + "\"}");
            postedReplay = replay;
        }
        PostPluginLog(post);
    }

    internal void Reply(string body, OverlayWindow? overlay, bool liveFrame, long? frameSequence, Action<string> post)
    {
        int separator = body.IndexOf(':');
        string token = separator < 0 ? body : body.Substring(0, separator);
        if (!Guid.TryParseExact(token, "N", out Guid request) || body.Length > 280_000)
        {
            return;
        }
        try
        {
            string? preview = separator < 0 ? null : ShowPreview(body.Substring(separator + 1), overlay, liveFrame);
            post(ReadDiagnostics(request, preview, overlay, frameSequence));
        }
        catch (Exception)
        {
            // The diagnostic request can time out without interrupting live input.
        }
    }

    internal long WriteLog(string level, string source, string code)
    {
        lock (gameInput.SyncRoot)
        {
            const int maximumEntries = 100;
            if (pluginLog.Count == maximumEntries)
            {
                pluginLog.Dequeue();
            }
            pluginLog.Enqueue(new HostLogEntry(++nextLogId, DateTimeOffset.UtcNow.ToUnixTimeMilliseconds(), level, source, code));
            return nextLogId;
        }
    }

    private void PostPluginLog(Action<string> post)
    {
        if (postedLogId == nextLogId)
        {
            return;
        }
        try
        {
            post(JsonSerializer.Serialize(new { kind = "pluginLog", entries = pluginLog.ToArray() }, DiagnosticsJson));
            postedLogId = nextLogId;
        }
        catch (Exception)
        {
            // Retry the snapshot without interrupting ordered input.
        }
    }

    private string ShowPreview(string encoded, OverlayWindow? overlay, bool liveFrame)
    {
        if (overlay is not { IsHandleCreated: true, IsDisposed: false, IsPositioning: false } || liveFrame)
        {
            return "Unavailable";
        }
        const int durationMs = 4000;
        string frame = JsonSerializer.Serialize(new { sourceId = "diagnostic", sequence = 1, expiresMs = durationMs, image = encoded }, DiagnosticsJson);
        OverlayMessage? message = OverlayMessage.Parse(frame, "diagnostic", 0, 0);
        if (message?.Image is not byte[] image)
        {
            return "Rejected";
        }
        ClosePreview();
        // Use a temporary native window so the live frame and saved position remain untouched.
        OverlayWindow preview = new() { ClientSize = overlay.ClientSize, Location = overlay.Location };
        try
        {
            preview.UpdateFrame(image);
            preview.Show();
            diagnosticOverlay = preview;
            diagnosticOverlayExpires = gameInput.Clock.ElapsedMilliseconds + durationMs;
            return "Displayed";
        }
        catch (Exception)
        {
            preview.Dispose();
            return "Rejected";
        }
    }

    internal void ClosePreview()
    {
        diagnosticOverlay?.Dispose();
        diagnosticOverlay = null;
    }

    private string ReadDiagnostics(Guid request, string? preview, OverlayWindow? overlay, long? frameSequence)
    {
        lock (gameInput.SyncRoot)
        {
            GameInputSession.Evidence evidence = gameInput.ReadEvidence();
            return JsonSerializer.Serialize(new
            {
                kind = "hostDiagnostics",
                requestId = request.ToString("N", CultureInfo.InvariantCulture),
                pluginVersion = typeof(Host).Assembly.GetName().Version?.ToString(),
                actVersion = typeof(FormActMain).Assembly.GetName().Version?.ToString(),
                evidence.GameBuild,
                evidence.Region,
                evidence.InputSource,
                evidence.ProcessSubscribed,
                evidence.PacketSubscribed,
                evidence.PacketProfile,
                evidence.PacketProfileIssue,
                evidence.PacketCallbacks,
                evidence.PacketInvalidFrames,
                evidence.PacketHeaderChecks,
                evidence.PacketAttachAttempts,
                evidence.PacketAttachFailures,
                evidence.PacketAttachLogId,
                evidence.GameSourceLost,
                evidence.PacketFamilies,
                evidence.UnsupportedFamilies,
                evidence.TerritoryResets,
                overlayReady = overlay is { IsHandleCreated: true, IsDisposed: false },
                overlayWidth = overlay?.ClientSize.Width,
                overlayHeight = overlay?.ClientSize.Height,
                overlayPositionVisible = overlay?.IsPositionVisible,
                overlayFrameSequence = evidence.InputSource is not null ? frameSequence : null,
                preview,
                captureStatus = gameInput.Capture.GetStatus(),
                captureStarted = gameInput.Capture.Started,
                captureStopped = gameInput.Capture.Stopped || gameInput.Capture.GetStatus() == "Ready",
                captureSaved = gameInput.Capture.Saved,
                replayStatus = gameInput.Capture.ReplayStatus,
                replayEvidence = gameInput.Capture.ReplayEvidence,
            }, DiagnosticsJson);
        }
    }


}
