using System;
using System.Diagnostics;
using System.Globalization;
using System.Reflection;

namespace Cactbot3.Host;

/// <summary>Reads a documented FFXIV plugin territory snapshot without a dependency on its loader context.</summary>
public static class FfxivSnapshot
{
    /// <summary>Returns a hexadecimal territory ID only when the plugin reports an active, nonzero territory.</summary>
    public static string? TryGetTerritory(object? plugin)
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
            MethodInfo? method = property?.PropertyType.GetMethod("GetCurrentTerritoryID", Type.EmptyTypes)
                ?? repository?.GetType().GetMethod("GetCurrentTerritoryID", Type.EmptyTypes);
            if (method?.Invoke(repository, null) is not uint territory || territory == 0
                || plugin.GetType().GetProperty("PluginStarted")?.GetValue(plugin) is not true || process.HasExited)
            {
                return null;
            }
            return territory.ToString("X", CultureInfo.InvariantCulture);
        }
        catch (Exception)
        {
            // A missing, incompatible, or stopped plugin must leave the territory unknown.
            return null;
        }
    }
}
