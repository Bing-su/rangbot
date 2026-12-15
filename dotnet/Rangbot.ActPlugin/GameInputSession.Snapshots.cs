using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Threading;
using System.Threading.Tasks;
using Advanced_Combat_Tracker;
using Rangbot.Host;

namespace Rangbot.ActPlugin;

// Optional snapshots and queries retain the session lock and revision checks so stale reads cannot enter a new source.
internal sealed partial class GameInputSession
{
    private long snapshotRevision;

    private long snapshotNextAttempt;

    private bool initialZoneResolved;

    private Task<FfxivSnapshot.GameMetadata>? snapshotTask;

    private string? publishedGameVersion;

    private bool memoryLinesRegistered;

    private long observedMetadataAt;

    private Task<double?>? distanceTask;

    private long nextDistanceAttempt;

    private GameMemoryReader? gameMemoryReader;

    private (InputBuffer Source, long Zone, long Player, long SampledAt,
        Dictionary<uint, Dictionary<string, string>> Actors)? positionSnapshot;

    private Task memoryReadTask = Task.CompletedTask;

    private TaskCompletionSource<bool> memorySampleUpdated = new(TaskCreationOptions.RunContinuationsAsynchronously);

    private readonly Dictionary<string, CancellationTokenSource> positionQueries = new();

    private long nextMemoryScan;

    private long contentFinderRevision = -1;

    private long nextCombatExport;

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
                || (distanceTask is not null && !distanceTask.IsCompleted))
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
            if (!await CompletesWithinReadTimeoutAsync(task))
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
                observedLogLanguage = locale;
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
                    CancelPositionQueries();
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
                        CancelPositionQueries();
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

    internal Task QueryCombatantsAsync(PositionQueryRequest request)
    {
        if (request.NamedTarget is { } named)
        {
            return QueryDistanceAsync(request, named.ZoneId, named.TargetName);
        }
        return QueryPositionsAsync(request);
    }

    private async Task QueryPositionsAsync(PositionQueryRequest request)
    {
        InputBuffer source;
        long revision;
        long identityRevision;
        using CancellationTokenSource cancelled = new();
        lock (SyncRoot)
        {
            if (input is not { HasLostInput: false } active || inputClock is null || request.SourceId != inputSource
                || request.Sequence > lastSentSequence + 1 || inputClock.ElapsedMilliseconds > request.ExpiresAtMs
                || positionQueries.ContainsKey(request.Id) || positionQueries.Count >= 4096)
            {
                return;
            }
            source = active;
            revision = zoneRevision;
            identityRevision = playerRevision;
            positionQueries.Add(request.Id, cancelled);
        }
        try
        {
            bool refresh = true;
            Dictionary<uint, Dictionary<string, string>>? lastSentActors = null;
            while (!cancelled.IsCancellationRequested)
            {
                Task updated;
                long remaining;
                lock (SyncRoot)
                {
                    if (cancelled.IsCancellationRequested || !ReferenceEquals(input, source) || source.HasLostInput || inputClock is null
                        || revision != zoneRevision || identityRevision != playerRevision)
                    {
                        return;
                    }
                    remaining = request.ExpiresAtMs - inputClock.ElapsedMilliseconds;
                    if (remaining < 0)
                    {
                        return;
                    }
                    if (positionSnapshot is { } sample && ReferenceEquals(sample.Source, source)
                        && !ReferenceEquals(sample.Actors, lastSentActors)
                        && sample.Zone == revision && sample.Player == identityRevision
                        && request.AcceptsSample(sample.SampledAt, inputClock.ElapsedMilliseconds)
                        && request.TryFormatReply(sample.Actors, sample.SampledAt, out string reply))
                    {
                        source.AddPositionQueryResult(reply);
                        lastSentActors = sample.Actors;
                        // The engine cancels after acceptance; transport may age this candidate out.
                        refresh = false;
                    }
                    if (remaining == 0)
                    {
                        return;
                    }
                    updated = memorySampleUpdated.Task;
                }
                // Only the first attempt requests a scan; later attempts reuse periodic samples.
                if (refresh)
                {
                    _ = PollGameMemoryAsync();
                    refresh = false;
                }
                using CancellationTokenSource wait = CancellationTokenSource.CreateLinkedTokenSource(cancelled.Token);
                await Task.WhenAny(updated, Task.Delay((int)Math.Min(remaining, int.MaxValue), wait.Token));
                wait.Cancel();
            }
        }
        finally
        {
            lock (SyncRoot)
            {
                if (positionQueries.TryGetValue(request.Id, out CancellationTokenSource? current)
                    && ReferenceEquals(current, cancelled))
                {
                    positionQueries.Remove(request.Id);
                }
            }
        }
    }

    internal void CancelPositionQuery(string value)
    {
        string[] fields = value.Split(['|'], 2);
        lock (SyncRoot)
        {
            if (fields.Length == 2 && fields[0] == inputSource
                && positionQueries.TryGetValue(fields[1], out CancellationTokenSource? cancelled))
            {
                cancelled.Cancel();
            }
        }
    }

    private void CancelPositionQueries()
    {
        List<CancellationTokenSource> pending = new(positionQueries.Values);
        positionQueries.Clear();
        foreach (CancellationTokenSource query in pending)
        {
            query.Cancel();
        }
    }

    private async Task QueryDistanceAsync(PositionQueryRequest request, string zoneId, string targetName)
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
                if (input is not { HasLostInput: false } active || inputClock is null || request.SourceId != inputSource
                    || request.Sequence > lastSentSequence + 1 || inputClock.ElapsedMilliseconds < nextDistanceAttempt
                    || inputClock.ElapsedMilliseconds > request.ExpiresAtMs
                    || (distanceTask is not null && !distanceTask.IsCompleted)
                    || (snapshotTask is not null && !snapshotTask.IsCompleted))
                {
                    return;
                }
                // Use the time before sampling as a conservative freshness bound.
                sampledAt = inputClock.ElapsedMilliseconds;
                nextDistanceAttempt = sampledAt + 1000;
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
                distanceTask = task;
            }
            if (!await CompletesWithinReadTimeoutAsync(task))
            {
                return;
            }
            double? distance = await task;
            lock (SyncRoot)
            {
                if (distance is double value && generation == startGeneration && revision == zoneRevision
                    && identityRevision == playerRevision
                    && inputClock is not null && inputClock.ElapsedMilliseconds <= request.ExpiresAtMs
                    && request.AcceptsSample(sampledAt, inputClock.ElapsedMilliseconds)
                    && ReferenceEquals(input, captured) && ReferenceEquals(distanceTask, task)
                    && captured.LossRevision == lossRevision)
                {
                    captured.AddPositionQueryResult(request.FormatDistance(value, sampledAt));
                }
            }
        }
        catch (Exception)
        {
            // Unavailable combatant data must not interrupt the input stream.
        }
    }

    private static async Task<bool> CompletesWithinReadTimeoutAsync(Task read)
    {
        using CancellationTokenSource timeout = new();
        Task completed = await Task.WhenAny(read, Task.Delay(500, timeout.Token)).ConfigureAwait(false);
        timeout.Cancel();
        return completed == read;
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

    private Task PollGameMemoryAsync()
    {
        lock (SyncRoot)
        {
            if (memoryReadTask.IsCompleted)
            {
                memoryReadTask = RefreshGameMemoryAsync();
            }
            return memoryReadTask;
        }
    }

    private async Task RefreshGameMemoryAsync()
    {
        try
        {
            await ReadGameMemoryAsync();
        }
        finally
        {
            lock (SyncRoot)
            {
                TaskCompletionSource<bool> updated = memorySampleUpdated;
                memorySampleUpdated = new(TaskCreationOptions.RunContinuationsAsynchronously);
                updated.SetResult(true);
            }
        }
    }

    private async Task ReadGameMemoryAsync()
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
            if (input is not { HasLostInput: false } active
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
                        reader = GameMemoryReader.TryCreate(process, FfxivMemoryLayout.SupportsSharedLayout(build, region));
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
                // Periodic polls and stale-cache queries share this actor scan.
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
    }
}
