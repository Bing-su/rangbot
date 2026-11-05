using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Threading.Tasks;
using System.Windows.Forms;
using Rangbot.Host;

namespace Rangbot.ActPlugin;

// Source observations and capture commands share the stream lock so a recording stays tied to one source.
internal sealed class PacketCaptureSession(object streamGate, Stopwatch clock)
{
    private readonly PacketCaptureLifecycle lifecycle = new();
    private long replayRevision;
    internal string ReplayStatus { get; private set; } = "Idle";
    internal PacketCapture.ReplayEvidence? ReplayEvidence { get; private set; }
    internal bool Started => lifecycle.Started;
    internal bool Stopped => lifecycle.Stopped;
    internal bool Saved => lifecycle.Saved;

    // The host holds the stream lock while reporting source updates, packets, and status.
    internal void Reset()
    {
        lifecycle.Reset();
        replayRevision++;
        ReplayStatus = "Idle";
        ReplayEvidence = null;
    }

    internal void ObserveSource(string? build, string? region) => lifecycle.Sample?.ObserveSource(build, region);

    internal void Stop() => lifecycle.Stop();

    internal void Add(byte[] packet) => lifecycle.Sample?.Add(clock.ElapsedMilliseconds, packet);

    internal IEnumerable<PacketCapture.SampleCount> Samples => lifecycle.Sample?.Samples ?? Array.Empty<PacketCapture.SampleCount>();

    internal string GetStatus() => lifecycle.GetStatus();

    internal async Task ReplayAsync(IWin32Window? owner)
    {
        long revision;
        lock (streamGate)
        {
            if (ReplayStatus == "Running")
            {
                return;
            }
            revision = ++replayRevision;
            ReplayStatus = "Running";
            ReplayEvidence = null;
        }
        string outcome = "Idle";
        PacketCapture.ReplayEvidence? evidence = null;
        try
        {
            using OpenFileDialog dialog = new() { Filter = "JSON (*.json)|*.json", CheckFileExists = true };
            if (dialog.ShowDialog(owner) == DialogResult.OK)
            {
                string file = dialog.FileName;
                evidence = await Task.Run(() =>
                {
                    using FileStream stream = File.OpenRead(file);
                    if (stream.Length > 16 * 1024 * 1024)
                    {
                        throw new InvalidDataException("Capture exceeds the replay bound.");
                    }
                    using StreamReader reader = new(stream);
                    return PacketCapture.Replay(reader);
                });
                outcome = "Completed";
            }
        }
        catch (Exception)
        {
            // Expose only a stable status; the path and capture bytes stay in the host.
            outcome = "Failed";
        }
        lock (streamGate)
        {
            if (revision == replayRevision)
            {
                ReplayStatus = outcome;
                ReplayEvidence = evidence;
            }
        }
    }

    internal void HandleCommand(string command, Func<(string? Build, string? Region, Version? PluginVersion)> getSource, IWin32Window? owner)
    {
        PacketCapture? sample;
        lock (streamGate)
        {
            switch (command)
            {
                case "discard":
                    lifecycle.Discard();
                    return;
                case "stop":
                    lifecycle.Stop();
                    return;
                case "save":
                    sample = lifecycle.BeginSave();
                    break;
                default:
                    if (command.StartsWith("start:", StringComparison.Ordinal))
                    {
                        lifecycle.TryStart(() => StartCapture(command, getSource));
                    }
                    return;
            }
        }
        if (sample is null)
        {
            return;
        }

        PacketCaptureLifecycle.SaveOutcome outcome = SaveCapture(sample, owner);
        lock (streamGate)
        {
            lifecycle.CompleteSave(sample, outcome);
        }
    }

    private PacketCapture? StartCapture(string command, Func<(string? Build, string? Region, Version? PluginVersion)> getSource)
    {
        (string? build, string? reportedRegion, Version? pluginVersion) = getSource();
        string? region = FfxivOpcodeProfiles.ResolveRegion(build, reportedRegion);
        string[] fields = command.Length <= 512 ? command.Split(':') : Array.Empty<string>();
        // A selection made for a previous profile must never record from the current one.
        return fields.Length == 4 && build is not null && region is not null && pluginVersion is not null
            && fields[1] == build && fields[2] == region
            ? PacketCapture.StartSelected(build, region, pluginVersion, clock.ElapsedMilliseconds,
                reportedRegion is not null, fields[3].Split(','))
            : null;
    }

    private static PacketCaptureLifecycle.SaveOutcome SaveCapture(PacketCapture sample, IWin32Window? owner)
    {
        try
        {
            // The capture stays in memory until the operator chooses a local destination.
            using SaveFileDialog dialog = new()
            {
                AddExtension = true,
                DefaultExt = "json",
                Filter = "JSON (*.json)|*.json",
                FileName = FormattableString.Invariant($"rangbot-packets-{DateTime.Now:yyyyMMdd-HHmmss}.json"),
                OverwritePrompt = false,
            };
            if (dialog.ShowDialog(owner) != DialogResult.OK)
            {
                return PacketCaptureLifecycle.SaveOutcome.Canceled;
            }
            using StreamWriter writer = new(new FileStream(dialog.FileName, FileMode.CreateNew));
            sample.Write(writer);
            return PacketCaptureLifecycle.SaveOutcome.Saved;
        }
        catch (Exception)
        {
            return PacketCaptureLifecycle.SaveOutcome.Failed;
        }
    }
}
