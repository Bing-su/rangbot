using System;

namespace Rangbot.Host;

// The caller serializes transitions. A save remains pending across a reset until its dialog returns.
internal sealed class PacketCaptureLifecycle
{
    internal enum SaveOutcome { Canceled, Saved, Failed }

    private enum Status { Idle, Unavailable, Recording, Ready, SaveFailed, Saved }

    private Status status;
    private PacketCapture? pendingSave;

    internal PacketCapture? Sample { get; private set; }
    internal bool Started { get; private set; }
    internal bool Stopped { get; private set; }
    internal bool Saved { get; private set; }

    internal string GetStatus() => (status == Status.Recording && Sample is { } sample && !sample.IsRecording()
        ? Status.Ready : status).ToString();

    internal void Reset()
    {
        Sample = null;
        status = Status.Idle;
        Started = false;
        Stopped = false;
        Saved = false;
    }

    internal void TryStart(Func<PacketCapture?> create)
    {
        if (pendingSave is not null || Sample is not null)
        {
            return;
        }
        Sample = create();
        status = Sample is null ? Status.Unavailable : Status.Recording;
        if (Sample is not null)
        {
            Started = true;
            Stopped = false;
            Saved = false;
        }
    }

    internal void Discard()
    {
        if (pendingSave is null)
        {
            Sample = null;
            status = Status.Idle;
        }
    }

    internal void Stop()
    {
        if (Sample is { } sample)
        {
            sample.Stop();
            Stopped = true;
            if (status != Status.SaveFailed)
            {
                status = Status.Ready;
            }
        }
    }

    internal PacketCapture? BeginSave()
    {
        if (pendingSave is not null || Sample is null)
        {
            return null;
        }
        Stop();
        status = Status.Ready;
        pendingSave = Sample;
        return pendingSave;
    }

    internal void CompleteSave(PacketCapture sample, SaveOutcome outcome)
    {
        if (!ReferenceEquals(pendingSave, sample))
        {
            return;
        }
        pendingSave = null;
        if (!ReferenceEquals(Sample, sample))
        {
            return;
        }
        switch (outcome)
        {
            case SaveOutcome.Saved:
                Sample = null;
                status = Status.Saved;
                Saved = true;
                break;
            case SaveOutcome.Failed:
                status = Status.SaveFailed;
                break;
        }
    }
}
