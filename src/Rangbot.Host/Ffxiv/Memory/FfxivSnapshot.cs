using System;
using System.Diagnostics;
using System.Globalization;
using System.Linq;
using System.Reflection;

namespace Rangbot.Host;

/// <summary>Reads public FFXIV repository snapshots across plugin loader contexts.</summary>
public static class FfxivSnapshot
{
    internal static bool SameActiveProcess(Process? first, Process? second)
    {
        try
        {
            // A PID alone can be reused after the original process exits.
            return first is not null && second is not null && !first.HasExited && !second.HasExited
                && first.Id == second.Id && first.StartTime == second.StartTime;
        }
        catch (Exception)
        {
            return false;
        }
    }

    internal readonly struct GameMetadata(
        Process? process, string? zone, string? version, string? locale, string? region, bool detached = false)
    {
        internal Process? Process { get; } = process;
        internal string? Zone { get; } = zone;
        internal string? Version { get; } = version;
        internal string? Locale { get; } = locale;
        internal string? Region { get; } = region;
        internal bool Detached { get; } = detached;
    }

    internal static GameMetadata ReadGameMetadata(
        object plugin, bool readZone, bool readVersion)
    {
        Process? process = ReadActiveRepository(plugin, "GetCurrentFFXIVProcess", out bool detached) as Process;
        if (process is null)
        {
            return new GameMetadata(null, null, null, null, null, detached);
        }
        if (!readZone && !readVersion)
        {
            return new GameMetadata(process, null, null, null, null);
        }
        GameMetadata metadata = new(
            process,
            readZone ? TryGetTerritory(plugin) : null,
            readVersion ? TryGetGameVersion(plugin) : null,
            readVersion ? TryGetLocale(plugin) : null,
            readVersion ? TryGetPacketRegion() : null);
        // Individually valid reads must not combine territory and build from different processes.
        Process? current = ReadActiveRepository(plugin, "GetCurrentFFXIVProcess", out detached) as Process;
        return SameActiveProcess(process, current) ? metadata : new GameMetadata(null, null, null, null, null, detached);
    }

    internal static IntPtr? TryGetPartyAddress(object plugin)
    {
        try
        {
            Type? signatureManager = AppDomain.CurrentDomain.GetAssemblies()
                .SingleOrDefault(assembly => assembly.GetName().Name == "FFXIV_ACT_Plugin.Memory")
                ?.GetType("FFXIV_ACT_Plugin.Memory.ISignatureManager");
            if (signatureManager is null || plugin.GetType().GetProperty("PluginStarted")?.GetValue(plugin) is not true)
            {
                return null;
            }
            // The pinned FFXIV plugin service exposes the GroupManager address as signature 0x50.
            object? container = plugin.GetType().GetField("_iocContainer", BindingFlags.Instance | BindingFlags.NonPublic)?.GetValue(plugin);
            object? service = container?.GetType().GetMethod("GetService", [typeof(Type)])?.Invoke(container, [signatureManager]);
            return signatureManager.GetMethod("Read", [typeof(int)])?.Invoke(service, [0x50]) is IntPtr address && address != IntPtr.Zero
                ? address : null;
        }
        catch (Exception)
        {
            // A changed plugin API leaves party memory unavailable.
            return null;
        }
    }

    /// <summary>Returns a hexadecimal territory ID only when the plugin reports an active, nonzero territory.</summary>
    public static string? TryGetTerritory(object? plugin)
        => ReadActiveRepository(plugin, "GetCurrentTerritoryID", out _) is uint territory && territory != 0
            ? territory.ToString("X", CultureInfo.InvariantCulture)
            : null;

    /// <summary>Returns the game build reported for an active process when available.</summary>
    public static string? TryGetGameVersion(object? plugin)
        => ReadActiveRepository(plugin, "GetGameVersion", out _) is string version && !string.IsNullOrWhiteSpace(version)
            ? version
            : null;

    /// <summary>Returns the selected client locale in the RSV producer format.</summary>
    public static string? TryGetLocale(object? plugin)
        => ReadActiveRepository(plugin, "GetSelectedLanguageID", out _)?.ToString() switch
        {
            "English" => "en",
            "French" => "fr",
            "German" => "de",
            "Japanese" => "ja",
            "Chinese" => "cn",
            "Korean" => "ko",
            "TraditionalChinese" or "7" => "tc",
            _ => null,
        };

    /// <summary>Reads the region selected by the packet source, independently of client language.</summary>
    public static string? TryGetPacketRegion()
    {
        try
        {
            Type? manager = Assembly.Load("Machina.FFXIV").GetType("Machina.FFXIV.Headers.Opcodes.OpcodeManager");
            object? instance = manager?.GetProperty("Instance")?.GetValue(null);
            return manager?.GetProperty("GameRegion")?.GetValue(instance)?.ToString() switch
            {
                "Global" => "Global",
                "Chinese" => "Chinese",
                "Korean" => "Korean",
                "TraditionalChinese" => "TC",
                _ => null,
            };
        }
        catch (Exception)
        {
            // Missing or incompatible packet metadata cannot establish a region.
            return null;
        }
    }

    private static object? ReadActiveRepository(object? plugin, string methodName, out bool detached)
    {
        detached = false;
        try
        {
            if (plugin is null || plugin.GetType().GetProperty("PluginStarted")?.GetValue(plugin) is not true)
            {
                return null;
            }
            PropertyInfo? property = plugin.GetType().GetProperty("DataRepository");
            object? repository = property?.GetValue(plugin);
            MethodInfo? getProcess = property?.PropertyType.GetMethod("GetCurrentFFXIVProcess", Type.EmptyTypes)
                ?? repository?.GetType().GetMethod("GetCurrentFFXIVProcess", Type.EmptyTypes);
            if (repository is null || getProcess is null)
            {
                return null;
            }
            object? before = getProcess.Invoke(repository, null);
            if (before is not Process process || process.HasExited)
            {
                // Only a successful observation of no live process establishes detachment.
                detached = (before is null or Process) && plugin.GetType().GetProperty("PluginStarted")?.GetValue(plugin) is true;
                return null;
            }
            object? value = process;
            if (methodName != "GetCurrentFFXIVProcess")
            {
                MethodInfo? method = property?.PropertyType.GetMethod(methodName, Type.EmptyTypes)
                    ?? repository?.GetType().GetMethod(methodName, Type.EmptyTypes);
                value = method?.Invoke(repository, null);
            }
            // The repository can detach or replace a process before its notification reaches the host.
            object? after = getProcess.Invoke(repository, null);
            if (plugin.GetType().GetProperty("PluginStarted")?.GetValue(plugin) is not true)
            {
                return null;
            }
            if (!SameActiveProcess(process, after as Process))
            {
                detached = after is null || (after is Process reported && reported.HasExited);
                return null;
            }
            return value;
        }
        catch (Exception)
        {
            // An incompatible or stopped plugin leaves the observation unavailable.
            return null;
        }
    }
}
