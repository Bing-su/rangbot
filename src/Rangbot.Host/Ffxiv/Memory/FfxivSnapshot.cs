using System;
using System.Diagnostics;
using System.Globalization;
using System.Linq;
using System.Reflection;

namespace Rangbot.Host;

/// <summary>Reads public FFXIV repository snapshots across plugin loader contexts.</summary>
public static class FfxivSnapshot
{
    /// <summary>Returns the process currently associated with the active game plugin.</summary>
    public static Process? TryGetProcess(object? plugin)
        => ReadActiveRepository(plugin, "GetCurrentFFXIVProcess") as Process;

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
        => ReadActiveRepository(plugin, "GetCurrentTerritoryID") is uint territory && territory != 0
            ? territory.ToString("X", CultureInfo.InvariantCulture)
            : null;

    /// <summary>Returns the game build reported for an active process when available.</summary>
    public static string? TryGetGameVersion(object? plugin)
        => ReadActiveRepository(plugin, "GetGameVersion") is string version && !string.IsNullOrWhiteSpace(version)
            ? version
            : null;

    /// <summary>Returns the selected client locale in the RSV producer format.</summary>
    public static string? TryGetLocale(object? plugin)
        => ReadActiveRepository(plugin, "GetSelectedLanguageID")?.ToString() switch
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

    private static object? ReadActiveRepository(object? plugin, string methodName)
    {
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
            if (getProcess?.Invoke(repository, null) is not Process process || process.HasExited)
            {
                return null;
            }
            MethodInfo? method = property?.PropertyType.GetMethod(methodName, Type.EmptyTypes)
                ?? repository?.GetType().GetMethod(methodName, Type.EmptyTypes);
            object? value = method?.Invoke(repository, null);
            if (plugin.GetType().GetProperty("PluginStarted")?.GetValue(plugin) is not true || process.HasExited)
            {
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
