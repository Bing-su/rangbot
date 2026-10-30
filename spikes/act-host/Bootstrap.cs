using System;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.CompilerServices;
using System.Windows.Forms;
using Advanced_Combat_Tracker;

namespace Cactbot3.ActSpike;

/// <summary>Loads the spike and resolves its bundled WebView2 dependencies in ACT.</summary>
public sealed class Plugin : IActPluginV1
{
    private IActPluginV1? host;
    private string? directory;

    /// <summary>Starts the host after installing its dependency resolver.</summary>
    public void InitPlugin(TabPage pluginScreenSpace, Label pluginStatusText)
    {
        if (host is not null)
        {
            throw new InvalidOperationException("The host spike is already initialized.");
        }
        string pluginPath = ActGlobals.oFormActMain.ActPlugins.FirstOrDefault(plugin => ReferenceEquals(plugin.pluginObj, this))?.pluginFile.FullName
            ?? throw new InvalidOperationException("ACT plugin path is unavailable.");
        directory = Path.GetDirectoryName(pluginPath)
            ?? throw new InvalidOperationException("Spike assembly directory is unavailable.");
        AppDomain.CurrentDomain.AssemblyResolve += ResolveWebView;
        try
        {
            host = CreateHost(directory);
            host.InitPlugin(pluginScreenSpace, pluginStatusText);
        }
        catch
        {
            host = null;
            AppDomain.CurrentDomain.AssemblyResolve -= ResolveWebView;
            directory = null;
            throw;
        }
    }

    /// <summary>Stops the host and removes the dependency resolver.</summary>
    public void DeInitPlugin()
    {
        try
        {
            host?.DeInitPlugin();
        }
        finally
        {
            host = null;
            AppDomain.CurrentDomain.AssemblyResolve -= ResolveWebView;
            directory = null;
        }
    }

    // ACT may load plugins without probing their directory; register before JIT resolves WebView2.
#pragma warning disable CA1859 // The interface keeps the bootstrap independent of WebView2 types.
    [MethodImpl(MethodImplOptions.NoInlining)]
    private static IActPluginV1 CreateHost(string directory) => new Host(directory);
#pragma warning restore CA1859

    private Assembly? ResolveWebView(object? sender, ResolveEventArgs args)
    {
        AssemblyName requested = new(args.Name);
        if (requested.Name != "Microsoft.Web.WebView2.Core" && requested.Name != "Microsoft.Web.WebView2.WinForms")
        {
            return null;
        }
        string path = Path.Combine(directory ?? throw new InvalidOperationException("Spike assembly directory is unavailable."), requested.Name + ".dll");
        if (!File.Exists(path) || AssemblyName.GetAssemblyName(path).FullName != requested.FullName)
        {
            return null;
        }
        return Assembly.LoadFrom(path);
    }
}
