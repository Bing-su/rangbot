using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.CompilerServices;
using System.Windows.Forms;
using Advanced_Combat_Tracker;

namespace Rangbot.ActPlugin;

/// <summary>Loads Rangbot and resolves its bundled dependencies in ACT.</summary>
public sealed class Plugin : IActPluginV1
{
    private static readonly Dictionary<string, Assembly> EmbeddedDependencies = new(StringComparer.Ordinal);
    private IActPluginV1? host;
    private string? directory;

    /// <summary>Starts the host after installing its dependency resolver.</summary>
    public void InitPlugin(TabPage pluginScreenSpace, Label pluginStatusText)
    {
        if (host is not null)
        {
            throw new InvalidOperationException("The ACT plugin is already initialized.");
        }
        string pluginPath = ActGlobals.oFormActMain.ActPlugins.FirstOrDefault(plugin => ReferenceEquals(plugin.pluginObj, this))?.pluginFile.FullName
            ?? throw new InvalidOperationException("ACT plugin path is unavailable.");
        directory = Path.GetDirectoryName(pluginPath)
            ?? throw new InvalidOperationException("ACT plugin assembly directory is unavailable.");
        AppDomain.CurrentDomain.AssemblyResolve += ResolveDependency;
        try
        {
            host = CreateHost(directory);
            host.InitPlugin(pluginScreenSpace, pluginStatusText);
        }
        catch
        {
            host = null;
            AppDomain.CurrentDomain.AssemblyResolve -= ResolveDependency;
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
            AppDomain.CurrentDomain.AssemblyResolve -= ResolveDependency;
            directory = null;
        }
    }

    // ACT may load plugins without probing their directory; register before JIT resolves dependencies.
#pragma warning disable CA1859 // The interface keeps the bootstrap independent of WebView2 types.
    [MethodImpl(MethodImplOptions.NoInlining)]
    private static IActPluginV1 CreateHost(string directory) => new Host(directory);
#pragma warning restore CA1859

    private Assembly? ResolveDependency(object? sender, ResolveEventArgs args)
    {
        Assembly plugin = typeof(Plugin).Assembly;
        AssemblyName requested = new(args.Name);
        lock (EmbeddedDependencies)
        {
            // ACT shares an AppDomain with other plugins. Resolve only Rangbot's own dependency chain.
            if (args.RequestingAssembly != plugin
                && (args.RequestingAssembly is null || !EmbeddedDependencies.ContainsValue(args.RequestingAssembly))
                && args.RequestingAssembly?.GetName().Name is not ("Microsoft.Web.WebView2.Core" or "Microsoft.Web.WebView2.WinForms"))
            {
                return null;
            }
            if (requested.Name is "Microsoft.Web.WebView2.Core" or "Microsoft.Web.WebView2.WinForms")
            {
                return ResolveWebViewDependency(requested);
            }
            if (!EmbeddedDependencies.TryGetValue(requested.Name, out Assembly? loaded))
            {
                using Stream? resource = plugin.GetManifestResourceStream("Rangbot.Dependencies." + requested.Name + ".dll");
                if (resource is null)
                {
                    return null;
                }
                using MemoryStream bytes = new();
                resource.CopyTo(bytes);
                loaded = Assembly.Load(bytes.ToArray());
                EmbeddedDependencies.Add(requested.Name, loaded);
            }
            AssemblyName actual = loaded.GetName();
            // Use framework LINQ here: resolving System.Memory from this method would recurse.
            bool compatible = string.Equals(actual.Name, requested.Name, StringComparison.OrdinalIgnoreCase)
                && string.Equals(actual.CultureName, requested.CultureName, StringComparison.OrdinalIgnoreCase)
                && Enumerable.SequenceEqual(actual.GetPublicKeyToken() ?? Array.Empty<byte>(), requested.GetPublicKeyToken() ?? Array.Empty<byte>())
                && actual.Version is not null && requested.Version is not null && actual.Version >= requested.Version;
            return compatible ? loaded : null;
        }
    }

    private Assembly? ResolveWebViewDependency(AssemblyName requested)
    {
        string root = directory ?? throw new InvalidOperationException("ACT plugin assembly directory is unavailable.");
        string webViewDirectory = Path.Combine(root, "webview2");
        // Packaged builds use a subdirectory. The SDK keeps local build dependencies next to the host.
        string path = Path.Combine(Directory.Exists(webViewDirectory) ? webViewDirectory : root, requested.Name + ".dll");
        if (!File.Exists(path) || AssemblyName.GetAssemblyName(path).FullName != requested.FullName)
        {
            return null;
        }
        // WebView2 locates its native loader relative to the on-disk Core assembly.
        return Assembly.LoadFrom(path);
    }
}
