using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.Text.Json;
using System.Threading.Tasks;
using Advanced_Combat_Tracker;
using Rangbot.Host;

namespace Rangbot.ActPlugin;

// Owns one ordered game input stream and the asynchronous work tied to its source.
internal sealed partial class GameInputSession : IDisposable
{
    private readonly Func<string, string, string, long> writeHostLog;
    private FormActMain? act;
    private readonly object countGate = new();
    internal object SyncRoot { get; } = new();
    internal Stopwatch Clock { get; } = Stopwatch.StartNew();
    private InputBuffer? input;
    private ChatFilter? chatFilter;
    private Stopwatch? inputClock;
    private string? inputSource;
    private long lastSentSequence;
    private long liveLines;
    private long importedLines;
    private long networkZone;
    private long networkCast;
    private long parsedZone;
    private long parsedCast;
    private long zoneRevision;
    private long playerRevision;
    private long startGeneration;
    private Task pagePreparation = Task.CompletedTask;

    internal PacketCaptureSession Capture { get; }

    private bool gameInputObserved;

    internal GameInputSession(Func<string, string, string, long> writeHostLog)
    {
        this.writeHostLog = writeHostLog;
        Capture = new PacketCaptureSession(SyncRoot, Clock);
    }

    internal Stopwatch? InputClock => inputClock;
    // The buffer still holds the terminal record, but overlay updates must stop immediately.
    internal string? InputSource => input is { HasLostInput: false } ? inputSource : null;
    // This observation belongs to the game process and can seed a new page's input connection.
    internal string? ReadLogLanguage() =>
        observedGameProcess is not null && Clock.ElapsedMilliseconds - observedMetadataAt <= 3000
            ? observedLogLanguage : null;

    internal long LastSentSequence => lastSentSequence;
    internal Action? InputAvailable { get; set; }

    internal void Attach(FormActMain form)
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
        act = form;
        act.OnLogLineRead += CountLine;
    }

    public void Dispose()
    {
        FfxivSubscription? oldSubscription;
        FfxivSubscription? oldNetworkSubscription;
        lock (SyncRoot)
        {
            startGeneration++;
            positionSnapshot = null;
            processSubscriptionRevision++;
            oldSubscription = processSubscription;
            oldNetworkSubscription = networkSubscription;
            processSubscription = null;
            networkSubscription = null;
            ResetPacketEvidence();
            gameMemoryReader = null;
            observedGameProcess = null;
            observedLogLanguage = null;
            packetAttachAttempts = 0;
            packetAttachFailures = 0;
            packetAttachLogId = null;
            gameSourceLost = null;
            nextMemoryScan = 0;
            Capture.Reset();
            processPlugin = null;
            gameInputObserved = false;
            CancelPositionQueries();
            input = null;
            ReplaceChatFilter(null);
        }
        oldSubscription?.Dispose();
        oldNetworkSubscription?.Dispose();
        if (act is not null)
        {
            act.OnLogLineRead -= CountLine;
            act = null;
        }
    }

    internal void DetachPage()
    {
        lock (SyncRoot)
        {
            startGeneration++;
            positionSnapshot = null;
            CancelPositionQueries();
            input = null;
            ReplaceChatFilter(null);
            gameInputObserved = false;
        }
    }

    internal async Task<bool> StartPageAsync(string json, Action<string> onStarted, Action<string> postConfigError)
    {
        long generation;
        string failure = string.Empty;
        Task<ChatFilter?> preparation;
        lock (SyncRoot)
        {
            DetachPage();
            generation = startGeneration;
            Task previous = pagePreparation;
            // Cold ECMAScript compilation must not block ACT; serialize retries and skip superseded requests.
            preparation = Task.Run(async () =>
            {
                await previous.ConfigureAwait(false);
                lock (SyncRoot)
                {
                    if (generation != startGeneration) { return null; }
                }
                return ChatFilter.Prepare(json, out failure);
            });
            pagePreparation = preparation;
        }
        ChatFilter? filter = await preparation;
        lock (SyncRoot)
        {
            if (ReferenceEquals(pagePreparation, preparation)) { pagePreparation = Task.CompletedTask; }
            if (generation != startGeneration)
            {
                filter?.Dispose();
                return false;
            }
            if (filter is null)
            {
                postConfigError(JsonSerializer.Serialize(new { kind = "inputConfigError", detail = failure }));
                return false;
            }
            StartPage(filter, onStarted);
            return true;
        }
    }

    internal void StartPage(ChatFilter nextFilter, Action<string> onStarted)
    {
        string sourceId = Guid.NewGuid().ToString("N", CultureInfo.InvariantCulture);
        Stopwatch clock = Stopwatch.StartNew();
        lock (SyncRoot)
        {
            startGeneration++;
            positionSnapshot = null;
            snapshotRevision = zoneRevision;
            snapshotNextAttempt = 0;
            initialZoneResolved = false;
            contentFinderRevision = -1;
            publishedGameVersion = null;
            memoryLinesRegistered = false;
            ResetPacketEvidence();
            gameInputObserved = false;
            nextDistanceAttempt = 0;
            CancelPositionQueries();
            input = null;
            ReplaceChatFilter(nextFilter);
            onStarted(sourceId);
            // The full 31-actor aggro snapshot can carry up to 60 effects per actor.
            input = new InputBuffer(sourceId, 2048, 16 * 1024, () => clock.ElapsedMilliseconds,
                maxOverlayCharacters: 256 * 1024, available: () => InputAvailable?.Invoke());
            inputClock = clock;
            inputSource = sourceId;
            lastSentSequence = 0;
        }
    }

    // Call under SyncRoot so the previous interpreter cannot be disposed during a callback.
    private void ReplaceChatFilter(ChatFilter? nextFilter)
    {
        ChatFilter? previous = chatFilter;
        chatFilter = nextFilter;
        if (!ReferenceEquals(previous, nextFilter))
        {
            previous?.Dispose();
        }
    }

    internal bool TryBroadcast(string payload)
    {
        lock (SyncRoot)
        {
            return input is { HasLostInput: false } active && BroadcastInput.IsValid(payload)
                && active.AddOverlayEvent(false, payload);
        }
    }

    internal void PollConnection()
    {
        CheckProcessSubscription();
        TryRepositorySnapshots();
    }

    internal void Poll()
    {
        PollConnection();
        _ = PollGameMemoryAsync();
        PublishCombatExports();
    }

    internal (long Live, long Imported, long ZoneNetwork, long CastNetwork, long ZoneParsed, long CastParsed) ReadCounts()
    {
        lock (countGate)
        {
            return (liveLines, importedLines, networkZone, networkCast, parsedZone, parsedCast);
        }
    }

    internal void Drain(Action<InputEvent> post, bool heartbeat = true)
    {
        if (input is null)
        {
            return;
        }
        // A lost connection must stop heartbeats so the page requests a fresh source.
        if (heartbeat && !input.HasLostInput)
        {
            input.AddTick();
        }
        foreach (InputEvent item in input.Drain())
        {
            try
            {
                post(item);
                lastSentSequence = item.Sequence;
            }
            catch
            {
                if (item.Kind == "sourceLost")
                {
                    input.RetrySourceLost(item);
                }
                else
                {
                    input.AddSourceLost();
                }
                throw;
            }
        }
    }

    internal object ReadCaptureStatus(PacketProfileStatus profile)
    {
        bool profileActive = profile == PacketProfileStatus.Active;
        string? region = profileActive ? FfxivOpcodeProfiles.ResolveRegion(packetBuild, packetRegion) : observedGameRegion;
        return new
        {
            kind = "packetCaptureStatus",
            status = Capture.GetStatus(),
            build = packetBuild ?? observedGameBuild,
            region,
            groups = FfxivOpcodeProfiles.CaptureGroups,
            captureOnlyGroups = Array.Empty<string>(),
            layouts = profileActive ? packetDecoder?.ReadEvidence() : null,
            samples = Capture.Samples,
        };
    }

    internal sealed class Evidence
    {
        internal string? GameBuild { get; set; }
        internal string? Region { get; set; }
        internal string? InputSource { get; set; }
        internal bool ProcessSubscribed { get; set; }
        internal bool PacketSubscribed { get; set; }
        internal string PacketProfile { get; set; } = string.Empty;
        internal string? PacketProfileIssue { get; set; }
        internal long PacketCallbacks { get; set; }
        internal long PacketInvalidFrames { get; set; }
        internal long PacketHeaderChecks { get; set; }
        internal long PacketAttachAttempts { get; set; }
        internal long PacketAttachFailures { get; set; }
        internal long? PacketAttachLogId { get; set; }
        internal string? GameSourceLost { get; set; }
        internal IReadOnlyCollection<FfxivPacketLogs.PacketEvidence> PacketFamilies { get; set; } = [];
        internal IEnumerable<string> UnsupportedFamilies { get; set; } = [];
        internal long TerritoryResets { get; set; }
    }

    internal Evidence ReadEvidence()
    {
        bool metadataCurrent = processSubscription is not null || Clock.ElapsedMilliseconds - observedMetadataAt <= 3000;
        bool sourceActive = input is { HasLostInput: false };
        return new Evidence
        {
            GameBuild = metadataCurrent ? observedGameBuild : null,
            Region = metadataCurrent ? observedGameRegion : null,
            InputSource = sourceActive ? inputSource : null,
            ProcessSubscribed = processSubscription is not null,
            PacketSubscribed = networkSubscription is not null,
            PacketProfile = GetPacketProfileStatus().ToString(),
            PacketProfileIssue = packetDecoder is null && packetRegion is null && FfxivOpcodeProfiles.NeedsRegion(packetBuild)
                ? "AMBIGUOUS_REGION" : null,
            PacketCallbacks = sourceActive ? packetCallbacks : 0,
            PacketInvalidFrames = sourceActive ? packetInvalidFrames : 0,
            PacketHeaderChecks = sourceActive ? packetHeaderChecks : 0,
            PacketAttachAttempts = packetAttachAttempts,
            PacketAttachFailures = packetAttachFailures,
            PacketAttachLogId = packetAttachLogId,
            GameSourceLost = gameSourceLost,
            PacketFamilies = packetDecoder?.ReadEvidence() ?? Array.Empty<FfxivPacketLogs.PacketEvidence>(),
            UnsupportedFamilies = packetDecoder?.UnsupportedFamilies() ?? Array.Empty<string>(),
            TerritoryResets = packetDecoder?.TerritoryResets ?? 0,
        };
    }

    private void CountLine(bool isImport, LogLineEventArgs args)
    {
        if (isImport)
        {
            lock (countGate)
            {
                importedLines++;
            }
            lock (SyncRoot)
            {
                try
                {
                    if (input is { HasLostInput: false } active
                        && args.originalLogLine is string original && !active.AddImportedLog(original))
                    {
                        gameInputObserved = false;
                    }
                }
                catch (Exception)
                {
                    // Match live input failure handling without retaining imported text in diagnostics.
                    CancelPositionQueries();
                    input = null;
                    ReplaceChatFilter(null);
                    gameInputObserved = false;
                }
            }
            return;
        }
        LogShape shape;
        lock (SyncRoot)
        {
            string? line = LogShapeClassifier.SelectCallbackLine(args.originalLogLine, args.logLine, chatFilter, out shape);
            if (line is null || shape == LogShape.NetworkZone || shape == LogShape.ParsedZone)
            {
                CancelPositionQueries();
                zoneRevision++;
                packetDecoder?.ResetTerritory(isTransition: line is not null);
                input?.ClearTerritorySnapshots();
            }
            if (input is { HasLostInput: false } active && (shape != LogShape.Other || line is null))
            {
                try
                {
                    if (line is null)
                    {
                        active.AddSourceLost();
                        gameInputObserved = false;
                    }
                    else
                    {
                        bool accepted = active.AddLog(false, line);
                        if (accepted && LogShapeClassifier.ReadPrimaryPlayerId(line) is uint player
                            && active.ObservePrimaryPlayer(player))
                        {
                            // Drop any player-scoped poll started before this identity record.
                            CancelPositionQueries();
                            playerRevision++;
                        }
                        if (accepted && LogShapeClassifier.IsPlayerStats(line))
                        {
                            // An older asynchronous repository read must not overwrite a newer job log.
                            CancelPositionQueries();
                            playerRevision++;
                        }
                        // Opaque startup records do not establish a game session. Player records can arrive before territory.
                        if (!accepted || shape != LogShape.NonGameRecord)
                        {
                            gameInputObserved = accepted;
                        }
                    }
                }
                catch (Exception)
                {
                    // A stopped heartbeat invalidates the page's session without exposing log content.
                    CancelPositionQueries();
                    input = null;
                    ReplaceChatFilter(null);
                    gameInputObserved = false;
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
}
