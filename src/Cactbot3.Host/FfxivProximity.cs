using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Reflection;

namespace Cactbot3.Host;

/// <summary>Reads the distance to the nearest named combatant using the FFXIV plugin's public repository.</summary>
public static class FfxivProximity
{
    private const uint InvalidActorId = 0xE0000000;
    /// <summary>Returns no distance when the required identity, positions, or territory are unavailable.</summary>
    public static double? TryGetDistance(object? plugin, string targetName, string zoneId)
    {
        if (plugin is null || string.IsNullOrEmpty(targetName) || targetName.Length > 128
            || !uint.TryParse(zoneId, NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture, out uint expectedZone)
            || expectedZone == 0)
        {
            return null;
        }
        try
        {
            if (FfxivSnapshot.TryGetTerritory(plugin) != expectedZone.ToString("X", CultureInfo.InvariantCulture))
            {
                return null;
            }
            PropertyInfo? property = plugin.GetType().GetProperty("DataRepository");
            object? repository = property?.GetValue(plugin);
            MethodInfo? playerMethod = property?.PropertyType.GetMethod("GetCurrentPlayerID", Type.EmptyTypes);
            MethodInfo? listMethod = property?.PropertyType.GetMethod("GetCombatantList", Type.EmptyTypes);
            if (playerMethod?.Invoke(repository, null) is not uint playerId || playerId == 0 || playerId == InvalidActorId
                || listMethod?.Invoke(repository, null) is not IEnumerable combatants)
            {
                return null;
            }
            (double X, double Y)? player = null;
            List<(double X, double Y)> targets = [];
            int count = 0;
            foreach (object? combatant in combatants)
            {
                if (++count > 4096 || combatant is null)
                {
                    return null;
                }
                Type type = combatant.GetType();
                if (type.GetProperty("ID")?.GetValue(combatant) is not uint id)
                {
                    return null;
                }
                if (id != playerId && !string.Equals(type.GetProperty("Name")?.GetValue(combatant) as string, targetName, StringComparison.Ordinal))
                {
                    continue;
                }
                if (type.GetProperty("PosX")?.GetValue(combatant) is not float x || float.IsNaN(x) || float.IsInfinity(x)
                    || type.GetProperty("PosY")?.GetValue(combatant) is not float y || float.IsNaN(y) || float.IsInfinity(y))
                {
                    return null;
                }
                if (id == playerId)
                {
                    if (player is not null)
                    {
                        return null;
                    }
                    player = (x, y);
                }
                else
                {
                    targets.Add((x, y));
                }
            }
            if (player is null || targets.Count == 0 || playerMethod.Invoke(repository, null) is not uint currentPlayer
                || currentPlayer != playerId || FfxivSnapshot.TryGetTerritory(plugin) != expectedZone.ToString("X", CultureInfo.InvariantCulture))
            {
                return null;
            }
            double nearest = double.PositiveInfinity;
            foreach ((double x, double y) in targets)
            {
                double dx = x - player.Value.X;
                double dy = y - player.Value.Y;
                nearest = Math.Min(nearest, Math.Sqrt((dx * dx) + (dy * dy)));
            }
            return double.IsInfinity(nearest) ? null : nearest;
        }
        catch (Exception)
        {
            // A missing or changing repository must not create a proximity result.
            return null;
        }
    }
}
