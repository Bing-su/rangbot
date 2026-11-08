using System;

namespace Rangbot.ActPlugin;

// Coalesce producer notifications without losing an input that arrives while the UI drains the previous batch.
internal sealed class InputDelivery(Action<Action> dispatch, Action drain) : IDisposable
{
    private readonly object gate = new();
    private bool pending;
    private bool requested;
    private bool disposed;

    internal void Request()
    {
        lock (gate)
        {
            if (disposed) { return; }
            requested = true;
            if (pending) { return; }
            pending = true;
        }
        try { dispatch(Deliver); }
        catch (Exception)
        {
            lock (gate)
            {
                pending = false;
                if (disposed) { return; }
            }
            throw;
        }
    }

    private void Deliver()
    {
        lock (gate)
        {
            if (disposed) { pending = false; return; }
            requested = false;
        }
        try { drain(); }
        finally
        {
            bool again;
            lock (gate)
            {
                pending = false;
                again = requested && !disposed;
            }
            if (again) { Request(); }
        }
    }

    public void Dispose()
    {
        lock (gate) { disposed = true; }
    }
}
