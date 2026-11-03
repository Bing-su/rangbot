using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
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
    private Task<(string? Zone, string? Version, string? Locale, string? Region)>? snapshotTask;
    private bool gameVersionPublished;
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
    private bool zoneObserved;
    private GameMemoryReader? gameMemoryReader;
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
    internal string? InputSource => input is null ? null : inputSource;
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
            processSubscriptionRevision++;
            oldSubscription = processSubscription;
            oldNetworkSubscription = networkSubscription;
            processSubscription = null;
            networkSubscription = null;
            packetDecoder = null;
            packetBuild = null;
            packetRegion = null;
            gameMemoryReader = null;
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
            zoneObserved = false;
            input = null;
            chatFilter = null;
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
            input = null;
            chatFilter = null;
            zoneObserved = false;
        }
    }

    internal void StartPage(ChatFilter nextFilter, Action<string> onStarted)
    {
        string sourceId = Guid.NewGuid().ToString("N", CultureInfo.InvariantCulture);
        Stopwatch clock = Stopwatch.StartNew();
        lock (SyncRoot)
        {
            startGeneration++;
            snapshotRevision = zoneRevision;
            snapshotNextAttempt = 0;
            initialZoneResolved = false;
            contentFinderRevision = -1;
            gameVersionPublished = false;
            observedGameBuild = null;
            observedGameRegion = null;
            packetCallbacks = 0;
            packetInvalidFrames = 0;
            packetHeaderChecks = 0;
            packetDecoder = null;
            zoneObserved = false;
            nextProximityAttempt = 0;
            input = null;
            chatFilter = nextFilter;
            onStarted(sourceId);
            // The full 31-actor aggro snapshot can carry up to 60 effects per actor.
            input = new InputBuffer(sourceId, 2048, 16 * 1024, () => clock.ElapsedMilliseconds, maxOverlayCharacters: 256 * 1024);
            inputClock = clock;
            inputSource = sourceId;
            lastSentSequence = 0;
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
        input.AddTick();
        foreach (InputEvent item in input.Drain())
        {
            try
            {
                post(item);
                lastSentSequence = item.Sequence;
            }
            catch
            {
                input.AddSourceLost();
                throw;
            }
        }
    }

    internal object ReadCaptureStatus(PacketProfileStatus profile)
    {
        bool profileActive = profile == PacketProfileStatus.Active;
        return new
        {
            kind = "packetCaptureStatus",
            status = Capture.GetStatus(),
            build = packetBuild ?? observedGameBuild,
            region = profileActive ? FfxivOpcodeProfiles.ResolveRegion(packetBuild, packetRegion) : observedGameRegion,
            groups = FfxivOpcodeProfiles.CaptureGroups,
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
                    if (input is not null && args.originalLogLine is string original && !input.AddImportedLog(original))
                    {
                        zoneObserved = false;
                    }
                }
                catch (Exception)
                {
                    // Match live input failure handling without retaining imported text in diagnostics.
                    input = null;
                    chatFilter = null;
                    zoneObserved = false;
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
            if (shape != LogShape.Other || line is null)
            {
                try
                {
                    if (line is null)
                    {
                        input?.AddSourceLost();
                        zoneObserved = false;
                    }
                    else
                    {
                        bool accepted = input?.AddLog(false, line) == true;
                        if (accepted && LogShapeClassifier.ReadPrimaryPlayerId(line) is uint player
                            && input?.ObservePrimaryPlayer(player) == true)
                        {
                            // Drop any player-scoped poll started before this identity record.
                            playerRevision++;
                        }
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

    private void TryRepositorySnapshots()
    {
        long generation;
        long revision;
        bool readZone;
        bool readVersion;
        lock (SyncRoot)
        {
            readZone = !initialZoneResolved && snapshotRevision == zoneRevision;
            readVersion = !gameVersionPublished || networkSubscription is not null || processSubscription is null;
            if (input is null || inputClock is null || input.HasLostInput
                || (!readZone && !readVersion) || inputClock.ElapsedMilliseconds < snapshotNextAttempt)
            {
                return;
            }
            snapshotNextAttempt = inputClock.ElapsedMilliseconds + 1000;
            generation = startGeneration;
            revision = zoneRevision;
        }
        _ = AddRepositorySnapshotsAsync(generation, revision, readZone, readVersion);
    }

    private async Task AddRepositorySnapshotsAsync(long generation, long revision, bool readZone, bool readVersion)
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
            Task<(string? Zone, string? Version, string? Locale, string? Region)> task = Task.Run(() => (
                readZone ? FfxivSnapshot.TryGetTerritory(plugin) : null,
                readVersion ? FfxivSnapshot.TryGetGameVersion(plugin) : null,
                readVersion ? FfxivSnapshot.TryGetLocale(plugin) : null,
                readVersion ? FfxivSnapshot.TryGetPacketRegion() : null));
            lock (SyncRoot)
            {
                snapshotTask = task;
            }
            if (await Task.WhenAny(task, Task.Delay(500)) != task)
            {
                return;
            }
            (string? zone, string? version, string? locale, string? region) = await task;
            lock (SyncRoot)
            {
                // Discard in-flight reads when the input stream, process, or territory changes.
                if (generation != startGeneration || revision != zoneRevision
                    || !ReferenceEquals(snapshotTask, task) || input is null || input.HasLostInput)
                {
                    return;
                }
                bool samePacketSource = networkSubscription is not null && ReferenceEquals(plugin, processPlugin);
                if (readVersion)
                {
                    // Repository metadata is evidence even when packet callback attachment fails.
                    observedGameBuild = version;
                    observedGameRegion = region;
                    observedMetadataAt = Clock.ElapsedMilliseconds;
                }
                if (readVersion && samePacketSource)
                {
                    // A confirmed capture cannot keep appending once its source metadata becomes unavailable.
                    Capture.ObserveSource(version, region);
                    packetDecoder?.UpdateLocale(locale);
                    if (version is null)
                    {
                        packetBuild = null;
                        packetRegion = null;
                        packetDecoder = null;
                        gameVersionPublished = false;
                    }
                }
                if (version is not null)
                {
                    if (!gameVersionPublished || (packetBuild is not null && packetBuild != version))
                    {
                        gameVersionPublished = input.AddGameVersion(version);
                    }
                    if (gameVersionPublished && samePacketSource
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
                                zoneObserved = false;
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
                ? FfxivSubscription.TryCreateProcess(plugin, _ => OnGameProcessChanged(revision))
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
                    if (network is not null && packetDecoder is null)
                    {
                        gameVersionPublished = false;
                    }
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

    private void OnGameProcessChanged(long revision)
    {
        lock (SyncRoot)
        {
            if (revision == processSubscriptionRevision)
            {
                if (zoneObserved && input is { HasLostInput: false })
                {
                    gameSourceLost = inputSource;
                }
                writeHostLog("info", "connection", "GAME_PROCESS_CHANGED");
                InvalidateGameSource();
            }
        }
    }

    private void InvalidateGameSource()
    {
        zoneRevision++;
        gameMemoryReader = null;
        nextMemoryScan = 0;
        input?.ClearTerritorySnapshots();
        gameVersionPublished = false;
        observedGameBuild = null;
        observedGameRegion = null;
        packetCallbacks = 0;
        packetInvalidFrames = 0;
        packetHeaderChecks = 0;
        packetDecoder = null;
        packetBuild = null;
        packetRegion = null;
        Capture.Stop();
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
                    if (evidence.ActualPayloadBytes != evidence.ExpectedPayloadBytes && evidence.LengthMismatches == 1)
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
                    else if (produced == 0 && evidence.ActualPayloadBytes == evidence.ExpectedPayloadBytes)
                    {
                        // Exact-length packets may be filtered or deduplicated by the decoder.
                        evidence.NoOutput++;
                    }
                }
                // The stream lock keeps the emitted records of this packet in one contiguous batch.
                if (overlayEvent is not null && !QueuePacketOutput(input, evidence, overlayEvent, isEvent: true))
                {
                    zoneObserved = false;
                    return;
                }
                foreach (string line in lines)
                {
                    if (!QueuePacketOutput(input, evidence, line, isEvent: false))
                    {
                        zoneObserved = false;
                        break;
                    }
                }
            }
            catch (Exception)
            {
                // Stop publishing if the source clock or sequence is exhausted.
                input = null;
                chatFilter = null;
                zoneObserved = false;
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

    internal async Task QueryProximityAsync(ProximityRequest request)
    {
        try
        {
            InputBuffer captured;
            long generation;
            long revision;
            long lossRevision;
            lock (SyncRoot)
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
                // An encounter may change while ACT is evaluating third-party exports.
                if (ReferenceEquals(source, input) && !source.HasLostInput && revision == zoneRevision
                    && ReferenceEquals(act?.ActiveZone?.ActiveEncounter, encounter)
                    && !source.AddCombatData(encounter.Active, summary, combatants))
                {
                    zoneObserved = false;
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
            (GameMemoryReader? resolved, bool? game, string? contentFinder, (byte Job, byte[] RawData)? gauge,
                Dictionary<uint, Dictionary<string, string>>? actors, string? party, string? enmity,
                string? targetData, string? targetableEnemies) = await Task.Run(() =>
            {
                Process? process = FfxivSnapshot.TryGetProcess(plugin);
                if (reader is not null && !reader.MatchesProcess(process))
                {
                    processChanged = true;
                    return default;
                }
                if (reader is null)
                {
                    string? build = FfxivSnapshot.TryGetGameVersion(plugin);
                    string? region = FfxivSnapshot.TryGetPacketRegion();
                    if (process is not null && FfxivOpcodeProfiles.ForBuild(build, region) is not null)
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
                    finderLine = FfxivMemoryLayout.FormatContentFinder(DateTime.Now, zone, zoneName, inside, fields);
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
                if (reader is not null && !reader.MatchesProcess(FfxivSnapshot.TryGetProcess(plugin)))
                {
                    processChanged = true;
                    return default;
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
                    InvalidateGameSource();
                    return;
                }
                gameMemoryReader = resolved;
                if (!source.AddCombatState(DateTime.Now, act.InCombat, game) || !source.AddJobGauge(gauge) || !source.AddParty(party))
                {
                    zoneObserved = false;
                    return;
                }
                if (game is bool inGameCombat && !source.AddCombatants(DateTime.Now, inGameCombat, actors))
                {
                    zoneObserved = false;
                    return;
                }
                if ((enmity is not null && !source.AddOverlayEvent(false, enmity))
                    || (targetData is not null && !source.AddOverlayEvent(false, targetData))
                    || (targetableEnemies is not null && !source.AddOverlayEvent(false, targetableEnemies)))
                {
                    zoneObserved = false;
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
                        zoneObserved = false;
                    }
                }
            }
        }
        catch (Exception)
        {
            // The optional observation is unavailable when the source cannot be read.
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
        if (!gameVersionPublished)
        {
            return PacketProfileStatus.WaitingForBuild;
        }
        return packetDecoder?.HasProfile is true ? PacketProfileStatus.Active : PacketProfileStatus.ProfileUnavailable;
    }
}
