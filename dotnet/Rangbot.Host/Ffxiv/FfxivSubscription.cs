using System;
using System.Diagnostics;
using System.Reflection;

namespace Rangbot.Host;

/// <summary>Owns a subscription to a public FFXIV plugin event.</summary>
public sealed class FfxivSubscription : IDisposable
{
    private readonly object subscription;
    private readonly EventInfo eventInfo;
    private readonly Delegate handler;
    private bool disposed;

    private FfxivSubscription(object subscription, EventInfo eventInfo, Delegate handler)
    {
        this.subscription = subscription;
        this.eventInfo = eventInfo;
        this.handler = handler;
    }

    /// <summary>Returns no subscription if the public event is unavailable or incompatible.</summary>
    public static FfxivSubscription? TryCreateProcess(object? plugin, Action<Process?> callback)
        => TryCreate(plugin, "ProcessChanged", callback);

    /// <summary>Subscribes to received server messages through the public network callback.</summary>
    public static FfxivSubscription? TryCreateNetwork(object? plugin, Action<string, long, byte[]> callback)
        => TryCreate(plugin, "NetworkReceived", callback);

    private static FfxivSubscription? TryCreate(object? plugin, string eventName, Delegate callback)
    {
        try
        {
            PropertyInfo? property = plugin?.GetType().GetProperty("DataSubscription");
            object? source = property?.GetValue(plugin);
            EventInfo? eventInfo = property?.PropertyType.GetEvent(eventName);
            if (source is null || eventInfo?.EventHandlerType is null || callback is null)
            {
                return null;
            }
            Delegate handler = Delegate.CreateDelegate(eventInfo.EventHandlerType, callback.Target, callback.Method);
            eventInfo.AddEventHandler(source, handler);
            return new FfxivSubscription(source, eventInfo, handler);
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
