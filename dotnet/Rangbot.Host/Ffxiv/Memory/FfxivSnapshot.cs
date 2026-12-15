using System;
using System.Collections;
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
        Process? process, string? zone, string? version, string? locale, string? region, bool detached = false,
        (uint Id, string? Name, byte Job)? player = null)
    {
        internal Process? Process { get; } = process;
        internal string? Zone { get; } = zone;
        internal string? Version { get; } = version;
        internal string? Locale { get; } = locale;
        internal string? Region { get; } = region;
        internal bool Detached { get; } = detached;
        internal (uint Id, string? Name, byte Job)? Player { get; } = player;
    }

    internal static GameMetadata ReadGameMetadata(
        object plugin, bool readZone, bool readVersion, bool readPlayer = false)
    {
        Process? process = ReadActiveRepository(plugin, "GetCurrentFFXIVProcess", out bool detached) as Process;
        if (process is null)
        {
            return new GameMetadata(null, null, null, null, null, detached);
        }
        if (!readZone && !readVersion && !readPlayer)
        {
            return new GameMetadata(process, null, null, null, null);
        }
        GameMetadata metadata = new(
            process,
            readZone ? TryGetTerritory(plugin) : null,
            readVersion ? TryGetGameVersion(plugin) : null,
            readVersion ? TryGetLocale(plugin) : null,
            readVersion ? TryGetPacketRegion() : null,
            player: readPlayer ? TryGetPlayer(plugin) : null);
        // Individually valid reads must not combine territory and build from different processes.
        Process? current = ReadActiveRepository(plugin, "GetCurrentFFXIVProcess", out detached) as Process;
        return SameActiveProcess(process, current) ? metadata : new GameMetadata(null, null, null, null, null, detached);
    }

    private static (uint Id, string? Name, byte Job)? TryGetPlayer(object plugin)
    {
        try
        {
            if (ReadActiveRepository(plugin, "GetCurrentPlayerID", out _) is not uint id || id is 0 or 0xE0000000
                || ReadActiveRepository(plugin, "GetCombatantList", out _) is not IEnumerable actors)
            {
                return null;
            }
            (uint Id, string? Name, byte Job)? player = null;
            int count = 0;
            foreach (object? actor in actors)
            {
                if (++count > 4096)
                {
                    return null;
                }
                if (actor is null || actor.GetType().GetProperty("ID")?.GetValue(actor) is not uint actorId || actorId != id)
                {
                    continue;
                }
                // The installed public Combatant.Job is Int32; the engine job contract is an unsigned byte.
                if (player is not null || actor.GetType().GetProperty("Job")?.GetValue(actor) is not int job || job is < 0 or > byte.MaxValue)
                {
                    return null;
                }
                player = (id, actor.GetType().GetProperty("Name")?.GetValue(actor) as string, (byte)job);
            }
            // The list must belong to the same current player as the identity read.
            return ReadActiveRepository(plugin, "GetCurrentPlayerID", out _) is uint current && current == id ? player : null;
        }
        catch (Exception)
        {
            // An optional player read must not discard independently available build/territory metadata.
            return null;
        }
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
            "English" or "1" => "en",
            "French" or "2" => "fr",
            "German" or "3" => "de",
            "Japanese" or "4" => "ja",
            "Chinese" or "5" => "cn",
            "Korean" or "6" => "ko",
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
