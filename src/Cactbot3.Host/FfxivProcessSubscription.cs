using System;
using System.Diagnostics;
using System.Reflection;

namespace Cactbot3.Host;

/// <summary>Subscribes to the FFXIV plugin's public process-change event.</summary>
public sealed class FfxivProcessSubscription : IDisposable
{
    private readonly object subscription;
    private readonly EventInfo eventInfo;
    private readonly Delegate handler;
    private bool disposed;

    private FfxivProcessSubscription(object subscription, EventInfo eventInfo, Delegate handler)
    {
        this.subscription = subscription;
        this.eventInfo = eventInfo;
        this.handler = handler;
    }

    /// <summary>Returns no subscription if the public event is unavailable or incompatible.</summary>
    public static FfxivProcessSubscription? TryCreate(object? plugin, Action<Process?> callback)
    {
        try
        {
            PropertyInfo? property = plugin?.GetType().GetProperty("DataSubscription");
            object? source = property?.GetValue(plugin);
            EventInfo? eventInfo = property?.PropertyType.GetEvent("ProcessChanged");
            if (source is null || eventInfo?.EventHandlerType is null || callback is null)
            {
                return null;
            }
            Delegate handler = Delegate.CreateDelegate(eventInfo.EventHandlerType, callback.Target, callback.Method);
            eventInfo.AddEventHandler(source, handler);
            return new FfxivProcessSubscription(source, eventInfo, handler);
        }
        catch (Exception)
        {
            // A missing or incompatible public event must leave log input usable.
            return null;
        }
    }

    /// <summary>Detaches the event handler when the host stops or changes plugins.</summary>
    public void Dispose()
    {
        if (disposed)
        {
            return;
        }
        disposed = true;
        try
        {
            eventInfo.RemoveEventHandler(subscription, handler);
        }
        catch (Exception)
        {
            // A plugin that has already stopped may no longer allow event removal.
        }
        GC.SuppressFinalize(this);
    }
}
