using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;
using Advanced_Combat_Tracker;
using Rangbot.Host;

namespace Rangbot.ActPlugin;

// Owns one ordered game input stream and the asynchronous work tied to its source.
internal sealed class GameInputSession : IDisposable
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
    private long snapshotRevision;
    private long snapshotNextAttempt;
    private bool initialZoneResolved;
    private Task<FfxivSnapshot.GameMetadata>? snapshotTask;
    private Process? observedGameProcess;
    private string? publishedGameVersion;
    private bool memoryLinesRegistered;
    private string? observedGameBuild;
    private string? observedGameRegion;
    private long observedMetadataAt;
    private long packetCallbacks;
    private long packetInvalidFrames;
    private long packetHeaderChecks;
    private long packetAttachAttempts;
    private long packetAttachFailures;
    private long? packetAttachLogId;
    private string? gameSourceLost;
    private FfxivPacketLogs? packetDecoder;
    private string? packetBuild;
    private string? packetRegion;
    internal PacketCaptureSession Capture { get; }
    private Task<double?>? proximityTask;
    private long nextProximityAttempt;
    private FfxivSubscription? processSubscription;
    private FfxivSubscription? networkSubscription;
    private object? processPlugin;
    private long processSubscriptionRevision;
    private long nextSubscriptionAttempt;
    private bool gameInputObserved;
    private GameMemoryReader? gameMemoryReader;
    private (InputBuffer Source, long Zone, long Player, long SampledAt,
        Dictionary<uint, Dictionary<string, string>> Actors)? positionSnapshot;
    private bool memoryReadPending;
    private long nextMemoryScan;
    private long contentFinderRevision = -1;
    private long nextCombatExport;

    internal GameInputSession(Func<string, string, string, long> writeHostLog)
    {
        this.writeHostLog = writeHostLog;
        Capture = new PacketCaptureSession(SyncRoot, Clock);
    }

    internal Stopwatch? InputClock => inputClock;
    // The buffer still holds the terminal record, but overlay updates must stop immediately.
    internal string? InputSource => input is { HasLostInput: false } ? inputSource : null;
    internal long LastSentSequence => lastSentSequence;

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
            packetDecoder = null;
            packetBuild = null;
            packetRegion = null;
            gameMemoryReader = null;
            observedGameProcess = null;
            observedGameBuild = null;
            observedGameRegion = null;
            packetCallbacks = 0;
            packetInvalidFrames = 0;
            packetHeaderChecks = 0;
            packetAttachAttempts = 0;
            packetAttachFailures = 0;
            packetAttachLogId = null;
            gameSourceLost = null;
            nextMemoryScan = 0;
            Capture.Reset();
            processPlugin = null;
            gameInputObserved = false;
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
            input = null;
            ReplaceChatFilter(null);
            gameInputObserved = false;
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
            observedGameBuild = null;
            observedGameRegion = null;
            packetCallbacks = 0;
            packetInvalidFrames = 0;
            packetHeaderChecks = 0;
            packetDecoder = null;
            packetBuild = null;
            packetRegion = null;
            gameInputObserved = false;
            nextProximityAttempt = 0;
            input = null;
            ReplaceChatFilter(nextFilter);
            onStarted(sourceId);
            // The full 31-actor aggro snapshot can carry up to 60 effects per actor.
            input = new InputBuffer(sourceId, 2048, 16 * 1024, () => clock.ElapsedMilliseconds, maxOverlayCharacters: 256 * 1024);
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

    internal void Drain(Action<InputEvent> post)
    {
        if (input is null)
        {
            return;
        }
        // A lost connection must stop heartbeats so the page requests a fresh source.
        if (!input.HasLostInput)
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
            captureOnlyGroups = profileActive
                ? FfxivOpcodeProfiles.CaptureCandidates(packetBuild, region)
                    .Select(candidate => candidate.Group).Distinct(StringComparer.Ordinal).ToArray()
                : Array.Empty<string>(),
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
                            playerRevision++;
                        }
                        if (accepted && LogShapeClassifier.IsPlayerStats(line))
                        {
                            // An older asynchronous repository read must not overwrite a newer job log.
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

    private void TryRepositorySnapshots()
    {
        long generation;
        long revision;
        bool readZone;
        lock (SyncRoot)
        {
            readZone = !initialZoneResolved && snapshotRevision == zoneRevision;
            if (input is null || inputClock is null || input.HasLostInput
                || inputClock.ElapsedMilliseconds < snapshotNextAttempt)
            {
                return;
            }
            snapshotNextAttempt = inputClock.ElapsedMilliseconds + 1000;
            generation = startGeneration;
            revision = zoneRevision;
        }
        _ = AddRepositorySnapshotsAsync(generation, revision, readZone);
    }

    private async Task AddRepositorySnapshotsAsync(long generation, long revision, bool readZone)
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
            long identityRevision;
            lock (SyncRoot)
            {
                identityRevision = playerRevision;
            }
            Task<FfxivSnapshot.GameMetadata> task = Task.Run(
                () => FfxivSnapshot.ReadGameMetadata(plugin, readZone, readVersion: true, readPlayer: true));
            lock (SyncRoot)
            {
                snapshotTask = task;
            }
            if (await Task.WhenAny(task, Task.Delay(500)) != task)
            {
                return;
            }
            FfxivSnapshot.GameMetadata metadata = await task;
            lock (SyncRoot)
            {
                // Discard in-flight reads when the input stream, process, or territory changes.
                if (generation != startGeneration || revision != zoneRevision
                    || !ReferenceEquals(snapshotTask, task) || input is null || input.HasLostInput)
                {
                    return;
                }
                if (metadata.Detached && observedGameProcess is not null)
                {
                    InvalidateGameSource(processChanged: true);
                    return;
                }
                if (metadata.Process is Process process)
                {
                    if (observedGameProcess is not null && !FfxivSnapshot.SameActiveProcess(observedGameProcess, process))
                    {
                        InvalidateGameSource(processChanged: true);
                        observedGameProcess = process;
                        return;
                    }
                    observedGameProcess = process;
                }
                string? zone = metadata.Zone;
                string? version = metadata.Version;
                string? locale = metadata.Locale;
                string? region = metadata.Region;
                bool samePacketSource = networkSubscription is not null && ReferenceEquals(plugin, processPlugin);
                // Repository metadata is evidence even when packet callback attachment fails.
                observedGameBuild = version;
                observedGameRegion = region;
                observedMetadataAt = Clock.ElapsedMilliseconds;
                if (samePacketSource)
                {
                    // A confirmed capture cannot keep appending once its source metadata becomes unavailable.
                    Capture.ObserveSource(version, region);
                    packetDecoder?.UpdateLocale(locale);
                    if (version is null)
                    {
                        packetBuild = null;
                        packetRegion = null;
                        packetDecoder = null;
                    }
                }
                if (version is not null)
                {
                    // Repository versions are published independently of the packet decoder's build.
                    if (!string.Equals(publishedGameVersion, version, StringComparison.Ordinal))
                    {
                        publishedGameVersion = input.AddGameVersion(version) ? version : null;
                        memoryLinesRegistered = false;
                    }
                    // Retry when an ambiguous build later acquires a region, independently of packet attachment.
                    if (publishedGameVersion is not null && !memoryLinesRegistered)
                    {
                        IReadOnlyList<string> registrations = new FfxivPacketLogs(version, locale, region).MemoryRegistrations(DateTime.Now);
                        foreach (string registration in registrations)
                        {
                            if (!input.AddLog(false, registration))
                            {
                                gameInputObserved = false;
                                break;
                            }
                        }
                        memoryLinesRegistered = registrations.Count > 0 && !input.HasLostInput;
                    }
                    if (publishedGameVersion is not null && samePacketSource
                        && (packetDecoder is null || packetBuild != version || packetRegion != region))
                    {
                        packetDecoder = null;
                        packetBuild = version;
                        packetRegion = region;
                        FfxivPacketLogs decoder = new(version, locale, region);
                        foreach (string registration in decoder.Registrations(DateTime.Now))
                        {
                            if (!input.AddLog(false, registration))
                            {
                                gameInputObserved = false;
                                break;
                            }
                        }
                        if (!input.HasLostInput && decoder.HasProfile)
                        {
                            packetDecoder = decoder;
                        }
                    }
                }
                if (zone is not null && !initialZoneResolved && !input.HasLostInput)
                {
                    // Reject polls started before this territory became the session baseline.
                    zoneRevision++;
                    packetDecoder?.ResetTerritory(isTransition: false);
                    input.AddZoneSnapshot(zone);
                    initialZoneResolved = true;
                    gameInputObserved = !input.HasLostInput;
                }
                if (identityRevision == playerRevision && metadata.Player is { } player && !input.HasLostInput)
                {
                    if (input.ObservePrimaryPlayer(player.Id))
                    {
                        playerRevision++;
                    }
                    if (!input.AddPlayerSnapshot(player.Id, player.Name, player.Job))
                    {
                        gameInputObserved = false;
                    }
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
            FfxivSubscription? previous = null;
            FfxivSubscription? previousNetwork = null;
            lock (SyncRoot)
            {
                if (processPlugin is not null && !ReferenceEquals(plugin, processPlugin))
                {
                    processSubscriptionRevision++;
                    previous = processSubscription;
                    previousNetwork = networkSubscription;
                    processSubscription = null;
                    networkSubscription = null;
                    processPlugin = null;
                    packetAttachAttempts = 0;
                    packetAttachFailures = 0;
                    packetAttachLogId = null;
                    InvalidateGameSource();
                }
            }
            previous?.Dispose();
            previousNetwork?.Dispose();
            FfxivSubscription? existing;
            long revision;
            lock (SyncRoot)
            {
                if (plugin is null || networkSubscription is not null || Clock.ElapsedMilliseconds < nextSubscriptionAttempt)
                {
                    return;
                }
                nextSubscriptionAttempt = Clock.ElapsedMilliseconds + 1000;
                existing = processSubscription;
                // Retry an unavailable network callback without replacing a working process handler.
                revision = existing is null ? ++processSubscriptionRevision : processSubscriptionRevision;
            }
            FfxivSubscription? created = existing is null
                ? FfxivSubscription.TryCreateProcess(plugin, next => OnGameProcessChanged(revision, next))
                : null;
            FfxivSubscription? process = existing ?? created;
            FfxivSubscription? network = process is null
                ? null
                : FfxivSubscription.TryCreateNetwork(plugin, (_, epoch, packet) => OnServerPacket(revision, epoch, packet));
            lock (SyncRoot)
            {
                if (process is not null && revision == processSubscriptionRevision)
                {
                    packetAttachAttempts++;
                    if (network is null)
                    {
                        packetAttachFailures++;
                        if (packetAttachFailures == 1)
                        {
                            packetAttachLogId = writeHostLog("warning", "packets", "PACKET_ATTACH_FAILED");
                        }
                    }
                    else
                    {
                        packetAttachLogId = writeHostLog("info", "packets", "PACKET_ATTACHED");
                    }
                }
                if (process is not null && revision == processSubscriptionRevision && networkSubscription is null)
                {
                    processPlugin = plugin;
                    processSubscription = process;
                    networkSubscription = network;
                    return;
                }
            }
            created?.Dispose();
            network?.Dispose();
        }
        catch (Exception)
        {
            // Missing process notifications leave the normal log stream available.
        }
    }

    private void OnGameProcessChanged(long revision, Process? process)
    {
        lock (SyncRoot)
        {
            // Repository reads may establish this process before the startup notification arrives.
            if (revision == processSubscriptionRevision && !FfxivSnapshot.SameActiveProcess(observedGameProcess, process))
            {
                writeHostLog("info", "connection", "GAME_PROCESS_CHANGED");
                InvalidateGameSource(processChanged: true);
                observedGameProcess = process;
            }
        }
    }

    private void InvalidateGameSource(bool processChanged = false)
    {
        zoneRevision++;
        gameMemoryReader = null;
        observedGameProcess = null;
        nextMemoryScan = 0;
        input?.ClearTerritorySnapshots();
        publishedGameVersion = null;
        observedGameBuild = null;
        observedGameRegion = null;
        packetCallbacks = 0;
        packetInvalidFrames = 0;
        packetHeaderChecks = 0;
        packetDecoder = null;
        packetBuild = null;
        packetRegion = null;
        Capture.Stop();
        if (!gameInputObserved && input is not null && !input.HasLostInput && !initialZoneResolved)
        {
            // A game starting before the first zone should allow a fresh initial query.
            snapshotRevision = zoneRevision;
        }
        if (gameInputObserved && input is { HasLostInput: false } active)
        {
            try
            {
                // Polling can detect the replacement before the process callback arrives.
                if (processChanged)
                {
                    gameSourceLost = inputSource;
                }
                active.AddSourceLost();
            }
            catch (Exception)
            {
                input = null;
                ReplaceChatFilter(null);
            }
        }
        gameInputObserved = false;
    }

    private void OnServerPacket(long revision, long epoch, byte[] packet)
    {
        lock (SyncRoot)
        {
            if (revision != processSubscriptionRevision)
            {
                return;
            }
            packetCallbacks++;
            Capture.Add(packet);
            if (input is null || packetDecoder is null || input.HasLostInput)
            {
                return;
            }
            try
            {
                packetHeaderChecks++;
                bool frameValid = FfxivPacketLogs.HasValidFrame(epoch, packet);
                if (!frameValid)
                {
                    packetInvalidFrames++;
                }
                FfxivPacketLogs.PacketEvidence? evidence = packetDecoder.ObservePacket(packet);
                IReadOnlyList<string> lines = packetDecoder.Decode(epoch, packet, out string? overlayEvent, out bool rejected);
                if (evidence is not null)
                {
                    if (evidence.ActualPayloadBytes < evidence.MinimumPayloadBytes && evidence.LengthMismatches == 1)
                    {
                        evidence.DecodeLogId = writeHostLog("warning", "packets", "PACKET_LENGTH_MISMATCH");
                    }
                    int produced = lines.Count + (overlayEvent is null ? 0 : 1);
                    evidence.Produced += produced;
                    if (produced > 0)
                    {
                        evidence.FirstSequence = null;
                        evidence.LastSequence = null;
                    }
                    if (rejected)
                    {
                        if (evidence.DecodeRejected == 0 && evidence.DecodeLogId is null)
                        {
                            evidence.DecodeLogId = writeHostLog("warning", "packets", "PACKET_PAYLOAD_REJECTED");
                        }
                        evidence.DecodeRejected++;
                    }
                    else if (produced == 0 && evidence.ActualPayloadBytes >= evidence.MinimumPayloadBytes)
                    {
                        // Readable packets may be filtered or deduplicated by the decoder.
                        evidence.NoOutput++;
                    }
                }
                // The stream lock keeps the emitted records of this packet in one contiguous batch.
                if (overlayEvent is not null)
                {
                    gameInputObserved = QueuePacketOutput(input, evidence, overlayEvent, isEvent: true);
                    if (!gameInputObserved)
                    {
                        return;
                    }
                }
                foreach (string line in lines)
                {
                    gameInputObserved = QueuePacketOutput(input, evidence, line, isEvent: false);
                    if (!gameInputObserved)
                    {
                        break;
                    }
                }
            }
            catch (Exception)
            {
                // Stop publishing if the source clock or sequence is exhausted.
                input = null;
                ReplaceChatFilter(null);
                gameInputObserved = false;
            }
        }
    }

    private static bool QueuePacketOutput(InputBuffer buffer, FfxivPacketLogs.PacketEvidence? evidence, string value, bool isEvent)
    {
        bool accepted = isEvent ? buffer.AddOverlayEvent(false, value) : buffer.AddLog(false, value);
        if (evidence is not null)
        {
            if (accepted)
            {
                evidence.Queued++;
                long sequence = buffer.LatestSequence;
                evidence.FirstSequence ??= sequence;
                evidence.LastSequence = sequence;
            }
            else
            {
                evidence.QueueRejected++;
            }
        }
        return accepted;
    }

    internal (string? Build, string? Region, Version? PluginVersion) GetCaptureSource()
        => (packetBuild, packetRegion,
            GetPacketProfileStatus() != PacketProfileStatus.Active ? null : processPlugin?.GetType().Assembly.GetName().Version);

    internal Task QueryCombatantsAsync(PositionQueryRequest request)
    {
        if (request.NamedTarget is { } named)
        {
            return QueryDistanceAsync(request.SourceId, request.Sequence, named.ZoneId, named.TargetName,
                (buffer, distance, sampledAt) => buffer.AddPositionQueryResult(request.FormatDistance(distance, sampledAt)));
        }
        QueryPositions(request);
        return Task.CompletedTask;
    }

    private void QueryPositions(PositionQueryRequest request)
    {
        lock (SyncRoot)
        {
            if (input is not { HasLostInput: false } active || request.SourceId != inputSource
                || request.Sequence > lastSentSequence + 1)
            {
                return;
            }
            if (positionSnapshot is { } cached && ReferenceEquals(cached.Source, active)
                && cached.Zone == zoneRevision && cached.Player == playerRevision)
            {
                active.AddPositionQueryResult(request.FormatReply(cached.Actors, cached.SampledAt));
                return;
            }
            active.AddPositionQueryResult(request.FormatReply(null, 0));
        }
    }

    internal Task QueryProximityAsync(ProximityRequest request) =>
        QueryDistanceAsync(request.SourceId, request.WatchId, request.ZoneId, request.TargetName,
            (buffer, distance, _) => buffer.AddProximity(request.WatchId, distance));

    private async Task QueryDistanceAsync(string sourceId, long sequence, string zoneId, string targetName,
        Action<InputBuffer, double, long> publish)
    {
        try
        {
            InputBuffer captured;
            long generation;
            long revision;
            long identityRevision;
            long lossRevision;
            long sampledAt;
            lock (SyncRoot)
            {
                if (input is not { HasLostInput: false } active || inputClock is null || sourceId != inputSource
                    || sequence > lastSentSequence + 1 || inputClock.ElapsedMilliseconds < nextProximityAttempt
                    || (proximityTask is not null && !proximityTask.IsCompleted)
                    || (snapshotTask is not null && !snapshotTask.IsCompleted))
                {
                    return;
                }
                // Use the time before sampling as a conservative freshness bound.
                sampledAt = inputClock.ElapsedMilliseconds;
                nextProximityAttempt = sampledAt + 1000;
                captured = active;
                generation = startGeneration;
                revision = zoneRevision;
                identityRevision = playerRevision;
                lossRevision = captured.LossRevision;
            }
            object? plugin = FindFfxivPlugin();
            if (plugin is null)
            {
                return;
            }
            Task<double?> task = Task.Run(() => FfxivProximity.TryGetDistance(plugin, targetName, zoneId));
            lock (SyncRoot)
            {
                proximityTask = task;
            }
            if (await Task.WhenAny(task, Task.Delay(500)) != task)
            {
                return;
            }
            double? distance = await task;
            lock (SyncRoot)
            {
                if (distance is double value && generation == startGeneration && revision == zoneRevision
                    && identityRevision == playerRevision
                    && ReferenceEquals(input, captured) && ReferenceEquals(proximityTask, task)
                    && captured.LossRevision == lossRevision)
                {
                    publish(captured, value, sampledAt);
                }
            }
        }
        catch (Exception)
        {
            // Unavailable combatant data must not interrupt the input stream.
        }
    }

    private void PublishCombatExports()
    {
        long now = Clock.ElapsedMilliseconds;
        if (now < nextCombatExport || ActGlobals.oFormImportProgress?.Visible == true
            || act?.ActiveZone?.ActiveEncounter is not EncounterData encounter
            || EncounterData.ExportVariables is null || CombatantData.ExportVariables is null)
        {
            return;
        }
        InputBuffer? source;
        long revision;
        lock (SyncRoot)
        {
            source = input;
            revision = zoneRevision;
        }
        if (source is null || source.HasLostInput)
        {
            return;
        }
        nextCombatExport = now + 1000;
        try
        {
            (Dictionary<string, string?> summary, Dictionary<string, Dictionary<string, string?>> combatants) = ActCombatExports.Read(encounter);
            lock (SyncRoot)
            {
                // ACT may export an old encounter before a game process attaches.
                if (ReferenceEquals(source, input) && !source.HasLostInput && revision == zoneRevision
                    && ReferenceEquals(act?.ActiveZone?.ActiveEncounter, encounter)
                    && !source.AddCombatData(encounter.Active, summary, combatants))
                {
                    gameInputObserved = false;
                }
            }
        }
        catch (Exception)
        {
            // An unavailable ACT export snapshot must not fabricate combat totals.
        }
    }

    private async Task PollGameMemoryAsync()
    {
        InputBuffer source;
        object plugin;
        GameMemoryReader? reader;
        long revision;
        long identityRevision;
        long sampledAt;
        string? zoneName;
        bool readContentFinder;
        lock (SyncRoot)
        {
            if (memoryReadPending || input is not { HasLostInput: false } active
                || processPlugin is not object current || act is null
                || (gameMemoryReader is null && Clock.ElapsedMilliseconds < nextMemoryScan))
            {
                return;
            }
            source = active;
            plugin = current;
            revision = zoneRevision;
            identityRevision = playerRevision;
            sampledAt = inputClock?.ElapsedMilliseconds ?? 0;
            zoneName = act.CurrentZone;
            readContentFinder = contentFinderRevision != revision && !string.IsNullOrWhiteSpace(zoneName);
            reader = gameMemoryReader;
            memoryReadPending = true;
            if (reader is null)
            {
                nextMemoryScan = Clock.ElapsedMilliseconds + 5000;
            }
        }
        try
        {
            bool processChanged = false;
            bool processUnavailable = false;
            (GameMemoryReader? resolved, bool? game, string? contentFinder, (byte Job, byte[] RawData)? gauge,
                Dictionary<uint, Dictionary<string, string>>? actors, string? party, string? enmity,
                string? targetData, string? targetableEnemies) = await Task.Run(() =>
            {
                FfxivSnapshot.GameMetadata gameSource = FfxivSnapshot.ReadGameMetadata(plugin, readZone: false, readVersion: reader is null);
                if (gameSource.Process is not Process process)
                {
                    processChanged = reader is not null && gameSource.Detached;
                    processUnavailable = !gameSource.Detached;
                    return default;
                }
                if (reader is not null && !reader.MatchesProcess(process))
                {
                    processChanged = true;
                    return default;
                }
                if (reader is null)
                {
                    string? build = gameSource.Version;
                    string? region = gameSource.Region;
                    if (FfxivOpcodeProfiles.ForBuild(build, region) is not null)
                    {
                        // The gauge and actor layout evidence currently covers this Global candidate.
                        reader = GameMemoryReader.TryCreate(process, build == "2026.10.16.0000.0000" && region == "Global");
                    }
                }
                string? finderLine = null;
                if (readContentFinder && zoneName is not null
                    && FfxivSnapshot.TryGetTerritory(plugin) is string zone
                    && reader?.ReadContentFinder() is (bool inside, byte[] fields)
                    && FfxivSnapshot.TryGetTerritory(plugin) == zone)
                {
                    finderLine = FfxivMemoryLayout.FormatContentFinder(DateTimeOffset.Now, zone, zoneName, inside, fields);
                }
                bool? combat = reader?.ReadCombat();
                // shortcut: use the 500 ms host poll until Windows measurements support a faster actor scan.
                string? aggro = null;
                string? targetPayload = null;
                string? enemies = null;
                // Enmity and target snapshots do not depend on the game combat flag.
                Dictionary<uint, Dictionary<string, string>>? observedActors =
                    reader?.ReadCombatants(out aggro, out targetPayload, out enemies);
                string? enmityPayload = FfxivEnmityHud.FormatEvent(aggro, reader?.ReadEnmityHud());
                (byte Job, byte[] RawData)? observedGauge = reader?.ReadJobGauge();
                string? observedParty = reader?.ReadParty(plugin);
                // The repository can replace the process before its notification reaches this host.
                if (reader is not null)
                {
                    FfxivSnapshot.GameMetadata currentSource = FfxivSnapshot.ReadGameMetadata(plugin, readZone: false, readVersion: false);
                    if (!reader.MatchesProcess(currentSource.Process))
                    {
                        processChanged = currentSource.Detached || currentSource.Process is not null;
                        processUnavailable = !processChanged;
                        return default;
                    }
                }
                return (reader, combat, finderLine, observedGauge, observedActors, observedParty, enmityPayload, targetPayload, enemies);
            });
            lock (SyncRoot)
            {
                // The scan can complete after a reconnect, process change or territory change.
                if (!ReferenceEquals(input, source) || source.HasLostInput || revision != zoneRevision
                    || identityRevision != playerRevision || act is null)
                {
                    return;
                }
                if (processChanged)
                {
                    InvalidateGameSource(processChanged: true);
                    return;
                }
                // An unavailable sample clears observations without terminating the stream or discarding the reader.
                gameMemoryReader = processUnavailable ? reader : resolved;
                // Keep the time before the scan as a conservative freshness bound.
                positionSnapshot = actors is null ? null : (source, revision, identityRevision, sampledAt, actors);
                long before = source.LatestSequence;
                if (!source.AddCombatState(DateTime.Now, act.InCombat, game) || !source.AddJobGauge(gauge) || !source.AddParty(party))
                {
                    gameInputObserved = false;
                    return;
                }
                if (game is bool inGameCombat && !source.AddCombatants(DateTime.Now, inGameCombat, actors))
                {
                    gameInputObserved = false;
                    return;
                }
                if (!source.AddTargetSnapshots(enmity, targetData, targetableEnemies))
                {
                    gameInputObserved = false;
                    return;
                }
                if (contentFinder is not null && act.CurrentZone == zoneName)
                {
                    if (source.AddLog(false, contentFinder))
                    {
                        contentFinderRevision = revision;
                    }
                    else
                    {
                        gameInputObserved = false;
                    }
                }
                if (!source.HasLostInput && source.LatestSequence != before)
                {
                    gameInputObserved = true;
                }
            }
        }
        catch (Exception)
        {
            lock (SyncRoot)
            {
                if (ReferenceEquals(input, source) && revision == zoneRevision && identityRevision == playerRevision)
                {
                    positionSnapshot = null;
                }
            }
        }
        finally
        {
            lock (SyncRoot)
            {
                memoryReadPending = false;
            }
        }
    }

    internal PacketProfileStatus GetPacketProfileStatus()
    {
        if (networkSubscription is null || input is null || input.HasLostInput)
        {
            return PacketProfileStatus.Unavailable;
        }
        if (packetBuild is null)
        {
            return PacketProfileStatus.WaitingForBuild;
        }
        return packetDecoder?.HasProfile is true ? PacketProfileStatus.Active : PacketProfileStatus.ProfileUnavailable;
    }
}
