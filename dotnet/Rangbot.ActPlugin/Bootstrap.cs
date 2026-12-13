using System;
using System.IO;
using System.Linq;
using System.Windows.Forms;
using Advanced_Combat_Tracker;

namespace Rangbot.ActPlugin;

/// <summary>ACT entry point. Each enable cycle owns a fresh host.</summary>
public sealed class Plugin : IActPluginV1
{
    private Host? host;

    /// <summary>Starts Rangbot beside the DLL registered in ACT.</summary>
    public void InitPlugin(TabPage pluginScreenSpace, Label pluginStatusText)
    {
        if (host is not null)
        {
            throw new InvalidOperationException("The ACT plugin is already initialized.");
        }
        string pluginPath = ActGlobals.oFormActMain.ActPlugins.FirstOrDefault(plugin => ReferenceEquals(plugin.pluginObj, this))?.pluginFile.FullName
            ?? throw new InvalidOperationException("ACT plugin path is unavailable.");
        string directory = Path.GetDirectoryName(pluginPath)
            ?? throw new InvalidOperationException("ACT plugin assembly directory is unavailable.");
        Host next = new(directory);
        next.Start(pluginScreenSpace, pluginStatusText);
        host = next;
    }

    /// <summary>Stops the current host and releases its subscriptions.</summary>
    public void DeInitPlugin()
    {
        Host? previous = host;
        host = null;
        previous?.Dispose();
    }
}
