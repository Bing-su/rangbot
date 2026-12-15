using System;
using System.Collections.Generic;
using System.Diagnostics;
using Advanced_Combat_Tracker;
using Rangbot.Host;

namespace Rangbot.ActPlugin;

// Keep process and packet subscriptions beside their invalidation rules; the session remains their single lifetime owner.
internal sealed partial class GameInputSession
{
    private Process? observedGameProcess;

    private string? observedGameBuild;

    private string? observedGameRegion;

    private string? observedLogLanguage;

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

    private FfxivSubscription? processSubscription;

    private FfxivSubscription? networkSubscription;

    private object? processPlugin;

    private long processSubscriptionRevision;

    private long nextSubscriptionAttempt;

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

    private void ResetPacketEvidence()
    {
        observedGameBuild = null;
        observedGameRegion = null;
        packetCallbacks = 0;
        packetInvalidFrames = 0;
        packetHeaderChecks = 0;
        packetDecoder = null;
        packetBuild = null;
        packetRegion = null;
    }

    private void InvalidateGameSource(bool processChanged = false)
    {
        CancelPositionQueries();
        zoneRevision++;
        gameMemoryReader = null;
        observedGameProcess = null;
        observedLogLanguage = null;
        nextMemoryScan = 0;
        input?.ClearTerritorySnapshots();
        publishedGameVersion = null;
        ResetPacketEvidence();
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
                CancelPositionQueries();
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
                CancelPositionQueries();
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
