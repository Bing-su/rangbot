using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Text;

#pragma warning disable CA1510, CA1512 // The shared source also targets .NET Framework 4.8.

namespace Rangbot.Host;

/// <summary>Buffers ordered input and signals loss if the bounded queue overflows.</summary>
public sealed class InputBuffer
{
    [DataContract]
    private sealed class GameVersionPayload(string eventType, string version)
    {
        [DataMember(Name = "type", Order = 0)]
        private readonly string type = eventType;
        [DataMember(Name = "gameVersion", Order = 1)]
        private readonly string gameVersion = version;
    }

    [DataContract]
    private sealed class CombatDataPayload(
        string eventType, string active, Dictionary<string, string?> encounter,
        Dictionary<string, Dictionary<string, string?>> combatants)
    {
        [DataMember(Name = "type")]
        private readonly string type = eventType;
        [DataMember(Name = "isActive")]
        private readonly string isActive = active;
        [DataMember(Name = "Encounter")]
        private readonly Dictionary<string, string?> encounterExports = encounter;
        [DataMember(Name = "Combatant")]
        private readonly Dictionary<string, Dictionary<string, string?>> combatantExports = combatants;
    }

    private const long MaxSafeInteger = 9_007_199_254_740_991;
    private readonly object gate = new();
    private readonly Queue<InputEvent> pending = new();
    private readonly ImportedLogBatch importedLogs;
    private readonly string sourceId;
    private readonly int capacity;
    private readonly int maxLineCharacters;
    private readonly int maxOverlayCharacters;
    private readonly long maxPendingCharacters;
    private long pendingCharacters;
    private readonly Func<long> clock;
    private long sequence;
    private long lastElapsed;
    private bool hasLostInput;
    private long lossRevision;
    private (bool Act, bool Game)? combat;
    private string? lastGauge;
    private string? lastParty;
    private bool targetSnapshotsAvailable;
    private uint? primaryPlayer;
    private (uint Id, string? Name, byte Job)? repositoryPlayer;
    private readonly CombatantChanges combatants = new();

    /// <summary>Creates a queue for one source connection and its monotonic clock.</summary>
    public InputBuffer(string sourceId, int capacity, int maxLineCharacters, Func<long> clock, int? maxOverlayCharacters = null)
    {
        if (string.IsNullOrWhiteSpace(sourceId))
        {
            throw new ArgumentException("A source ID is required.", nameof(sourceId));
        }
        if (capacity <= 0)
        {
            throw new ArgumentOutOfRangeException(nameof(capacity));
        }
        if (maxLineCharacters <= 0)
        {
            throw new ArgumentOutOfRangeException(nameof(maxLineCharacters));
        }
        if (maxOverlayCharacters is <= 0)
        {
            throw new ArgumentOutOfRangeException(nameof(maxOverlayCharacters));
        }
        this.sourceId = sourceId;
        this.capacity = capacity;
        this.maxLineCharacters = maxLineCharacters;
        importedLogs = new ImportedLogBatch(maxLineCharacters);
        this.maxOverlayCharacters = maxOverlayCharacters ?? maxLineCharacters;
        // Larger snapshots must not increase the worst-case queued text budget.
        maxPendingCharacters = (long)capacity * maxLineCharacters;
        this.clock = clock ?? throw new ArgumentNullException(nameof(clock));
    }

    /// <summary>Captures one live or imported ACT log line.</summary>
    /// <returns>False when the source is lost, including when this line exceeds a bound.</returns>
    public bool AddLog(bool imported, string line)
    {
        if (line is null)
        {
            throw new ArgumentNullException(nameof(line));
        }
        if (line.Length > maxLineCharacters)
        {
            Add("sourceLost", null, null);
            return false;
        }
        return Add("log", imported, line);
    }

    /// <summary>Captures a producer event as JSON text on the same source clock as logs and controls.</summary>
    /// <returns>False when the source is lost, including when this event exceeds a bound.</returns>
    public bool AddOverlayEvent(bool imported, string payload)
    {
        if (payload is null)
        {
            throw new ArgumentNullException(nameof(payload));
        }
        // Apply the configured text bound before copying into the queue; schema validation belongs at the engine boundary.
        if (payload.Length > maxOverlayCharacters)
        {
            Add("sourceLost", null, null);
            return false;
        }
        return Add("overlayEvent", imported, null, payload: payload);
    }

    /// <summary>Captures the build reported by the active game's repository.</summary>
    /// <returns>False when the source is lost, including when this event exceeds a bound.</returns>
    public bool AddGameVersion(string version)
    {
        if (string.IsNullOrWhiteSpace(version))
        {
            throw new ArgumentException("A game version is required.", nameof(version));
        }
        using MemoryStream stream = new();
        new DataContractJsonSerializer(typeof(GameVersionPayload)).WriteObject(stream, new GameVersionPayload("GameVersion", version));
        return AddOverlayEvent(false, Encoding.UTF8.GetString(stream.ToArray()));
    }

    /// <summary>Buffers imported evidence without feeding it to the live numbered-log parser.</summary>
    public bool AddImportedLog(string line)
    {
        if (line is null)
        {
            throw new ArgumentNullException(nameof(line));
        }
        if (line.Length > maxLineCharacters)
        {
            AddSourceLost();
            return false;
        }
        string encoded = ImportedLogBatch.EncodeLine(line);
        lock (gate)
        {
            if (hasLostInput)
            {
                return false;
            }
            if (!importedLogs.FitsAlone(encoded))
            {
                return Add("sourceLost", null, null);
            }
            if (!importedLogs.FitsInBatch(encoded) && !FlushImportedLogs())
            {
                return false;
            }
            importedLogs.Append(encoded);
            return true;
        }
    }

    /// <summary>Publishes line 260 for the first known state and each change of either source flag.</summary>
    public bool AddCombatState(DateTime timestamp, bool act, bool? game)
    {
        lock (gate)
        {
            if (game is not bool gameFlag)
            {
                // Withdraw the last known state once, without turning an unreadable flag into combat end.
                if (combat is not null && !Add("combatStateUnavailable", null, null))
                {
                    return false;
                }
                combat = null;
                return true;
            }
            if (combat == (act, gameFlag))
            {
                return true;
            }
            int actChanged = combat?.Act != act ? 1 : 0;
            int gameChanged = combat?.Game != gameFlag ? 1 : 0;
            string line = FormattableString.Invariant($"[{timestamp:HH:mm:ss.fff}] 260 104:{(act ? 1 : 0)}:{(gameFlag ? 1 : 0)}:{actChanged}:{gameChanged}");
            if (!AddLog(false, line))
            {
                return false;
            }
            combat = (act, gameFlag);
            return true;
        }
    }

    internal bool AddJobGauge((byte Job, byte[] RawData)? gauge)
    {
        lock (gate)
        {
            if (gauge is not (byte job, byte[] data))
            {
                // Report only a transition from known data, so repeated failed polls stay quiet.
                if (lastGauge is not null && !Add("jobGaugeUnavailable", null, null))
                {
                    return false;
                }
                lastGauge = null;
                return true;
            }
            // The native snapshot contains no legacy Data object or exported pointers.
            string bytes = string.Join(",", data.Select(value => value.ToString(CultureInfo.InvariantCulture)));
            string payload = FormattableString.Invariant($"{{\"type\":\"JobGaugeChanged\",\"Job\":{job},\"RawData\":[{bytes}],\"Data\":null,\"GaugeLayout\":\"FFXIVClientStructs:b69073ae2d789527fc1b9a78aa7aa590e0f299dc\"}}");
            if (payload == lastGauge)
            {
                return true;
            }
            if (!AddOverlayEvent(false, payload))
            {
                return false;
            }
            lastGauge = payload;
            return true;
        }
    }

    internal bool AddCombatData(bool active, Dictionary<string, string?> encounter, Dictionary<string, Dictionary<string, string?>> combatants)
    {
        // ACT export names are JSON object keys, including plugin-specific names.
        using MemoryStream stream = new();
        DataContractJsonSerializer serializer = new(typeof(CombatDataPayload), new DataContractJsonSerializerSettings
        {
            UseSimpleDictionaryFormat = true,
        });
        serializer.WriteObject(stream, new CombatDataPayload("CombatData", active ? "true" : "false", encounter, combatants));
        return AddOverlayEvent(false, Encoding.UTF8.GetString(stream.ToArray()));
    }

    internal bool AddParty(string? payload)
    {
        lock (gate)
        {
            if (payload is null && lastParty is not null && !Add("partyRosterUnavailable", null, null))
            {
                return false;
            }
            if (payload is not null && payload != lastParty && !AddOverlayEvent(false, payload))
            {
                return false;
            }
            lastParty = payload;
            return true;
        }
    }

    internal bool AddTargetSnapshots(string? enmity, string? targetData, string? targetableEnemies)
    {
        lock (gate)
        {
            bool available = enmity is not null || targetData is not null || targetableEnemies is not null;
            if (!available && !targetSnapshotsAvailable)
            {
                return !hasLostInput;
            }
            // Withdraw unreadable snapshots explicitly; null differs from a successfully observed empty list.
            bool accepted = AddOverlayEvent(false, enmity ?? "{\"type\":\"EnmityAggroList\",\"AggroList\":null,\"EnmityHudList\":null}")
                && AddOverlayEvent(false, targetData ?? "{\"type\":\"EnmityTargetData\",\"Target\":null,\"Focus\":null,\"Hover\":null,\"TargetOfTarget\":null,\"Entries\":null}")
                && AddOverlayEvent(false, targetableEnemies ?? "{\"type\":\"TargetableEnemies\",\"TargetableEnemyList\":null}");
            targetSnapshotsAvailable = accepted && available;
            return accepted;
        }
    }

    internal bool AddCombatants(DateTime time, bool inGameCombat, IReadOnlyDictionary<uint, Dictionary<string, string>>? snapshot)
    {
        lock (gate)
        {
            if (hasLostInput)
            {
                return false;
            }
            foreach (string line in combatants.Observe(time, clock(), inGameCombat, snapshot))
            {
                if (!AddLog(false, line))
                {
                    return false;
                }
            }
            return true;
        }
    }

    internal void ClearTerritorySnapshots()
    {
        lock (gate)
        {
            // The session clears its world on territory entry. Republish unchanged observations.
            combat = null;
            primaryPlayer = null;
            repositoryPlayer = null;
            lastGauge = null;
            lastParty = null;
            combatants.Clear();
            targetSnapshotsAvailable = false;
        }
    }

    internal bool ObservePrimaryPlayer(uint id)
    {
        lock (gate)
        {
            if (id == primaryPlayer && id is not (0 or 0xE0000000))
            {
                return false;
            }
            // The engine clears player-scoped observations on establishment, replacement or loss.
            primaryPlayer = id;
            repositoryPlayer = null;
            lastGauge = null;
            lastParty = null;
            combatants.Clear();
            targetSnapshotsAvailable = false;
            return true;
        }
    }

    /// <summary>Captures an explicit clock update.</summary>
    public void AddTick() => Add("tick", null, null);

    // Preserve actual repository fields without fabricating the other PlayerStats log fields.
    internal bool AddPlayerSnapshot(uint id, string? name, byte job)
    {
        lock (gate)
        {
            if (repositoryPlayer == (id, name, job))
            {
                return !hasLostInput;
            }
            bool accepted = Add("playerSnapshot", null, null, playerId: id.ToString("X8", CultureInfo.InvariantCulture), playerName: name, job: job);
            if (accepted)
            {
                repositoryPlayer = (id, name, job);
            }
            return accepted;
        }
    }

    /// <summary>Captures a territory snapshot from the FFXIV plugin's public repository.</summary>
    public void AddZoneSnapshot(string zoneId)
    {
        if (!uint.TryParse(zoneId, NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture, out uint value) || value == 0)
        {
            throw new ArgumentException("A nonzero hexadecimal territory ID is required.", nameof(zoneId));
        }
        lock (gate)
        {
            ClearTerritorySnapshots();
            Add("zoneSnapshot", null, null, value.ToString("X", CultureInfo.InvariantCulture));
        }
    }

    /// <summary>Captures a proximity measurement associated with one watch.</summary>
    public void AddProximity(long watchId, double distance)
    {
        if (watchId <= 0 || watchId > MaxSafeInteger || double.IsNaN(distance) || double.IsInfinity(distance) || distance < 0)
        {
            throw new ArgumentException("A valid watch ID and finite distance are required.");
        }
        Add("proximity", null, null, null, watchId, distance);
    }

    internal bool AddPositionQueryResult(string payload) => Add("positionQueryResult", null, null, payload: payload);

    /// <summary>Discards unseen inputs and signals that the source is no longer continuous.</summary>
    public void AddSourceLost() => Add("sourceLost", null, null);

    internal void RetrySourceLost(InputEvent item)
    {
        lock (gate)
        {
            // A failed transport post may retry the terminal record without advancing the sequence.
            if (hasLostInput && item.Kind == "sourceLost" && item.SourceId == sourceId
                && item.Sequence == sequence && pending.Count == 0)
            {
                pending.Enqueue(item);
            }
        }
    }

    /// <summary>Requests a fight reset without discarding the known zone.</summary>
    public void AddReset() => Add("reset", null, null);

    /// <summary>Indicates whether this connection has lost input since it began.</summary>
    public bool HasLostInput
    {
        get
        {
            lock (gate)
            {
                return hasLostInput;
            }
        }
    }

    /// <summary>Identifies changes in stream continuity within this connection.</summary>
    public long LossRevision
    {
        get
        {
            lock (gate)
            {
                return lossRevision;
            }
        }
    }

    internal long LatestSequence
    {
        get
        {
            lock (gate)
            {
                return sequence;
            }
        }
    }

    /// <summary>Removes and returns the currently buffered inputs in order.</summary>
    public IReadOnlyList<InputEvent> Drain()
    {
        lock (gate)
        {
            FlushImportedLogs();
            InputEvent[] result = pending.ToArray();
            pending.Clear();
            pendingCharacters = 0;
            return result;
        }
    }

    private bool Add(string kind, bool? imported, string? line, string? zoneId = null, long? watchId = null, double? distance = null, string? payload = null,
        string? playerId = null, string? playerName = null, byte? job = null)
    {
        lock (gate)
        {
            // A lost source can drain its terminal record but cannot issue more input.
            if (hasLostInput)
            {
                return false;
            }
            if (kind == "sourceLost")
            {
                importedLogs.Clear();
            }
            else if (!FlushImportedLogs())
            {
                return false;
            }
            return Enqueue(kind, imported, line, zoneId, watchId, distance, payload, playerId, playerName, job);
        }
    }

    // Flush before any other input so an import batch never crosses a live record or control.
    private bool FlushImportedLogs()
    {
        string? payload = importedLogs.TakePayload();
        return payload is null || Enqueue("overlayEvent", false, null, null, null, null, payload);
    }

    private bool Enqueue(string kind, bool? imported, string? line, string? zoneId, long? watchId, double? distance, string? payload,
        string? playerId = null, string? playerName = null, byte? job = null)
    {
        long elapsed = clock();
        if (elapsed < lastElapsed || elapsed > MaxSafeInteger)
        {
            throw new InvalidOperationException("The source clock is outside its monotonic safe range.");
        }
        if (sequence >= MaxSafeInteger)
        {
            throw new InvalidOperationException("The input sequence is exhausted.");
        }
        sequence++;
        lastElapsed = elapsed;
        long characters = (long)(line?.Length ?? payload?.Length ?? 0) + (playerId?.Length ?? 0) + (playerName?.Length ?? 0);
        if (kind == "sourceLost" || pending.Count == capacity || characters > maxPendingCharacters - pendingCharacters)
        {
            hasLostInput = true;
            lossRevision++;
            combat = null;
            lastGauge = null;
            lastParty = null;
            primaryPlayer = null;
            repositoryPlayer = null;
            combatants.Clear();
            targetSnapshotsAvailable = false;
            // Invalidate all unseen data so consumers cannot continue from a partial stream.
            pending.Clear();
            pendingCharacters = 0;
            pending.Enqueue(new InputEvent(sourceId, sequence, elapsed, "sourceLost", null, null));
            return false;
        }
        pending.Enqueue(new InputEvent(sourceId, sequence, elapsed, kind, imported, line, zoneId, watchId, distance, payload, playerId, playerName, job));
        pendingCharacters += characters;
        return true;
    }
}
