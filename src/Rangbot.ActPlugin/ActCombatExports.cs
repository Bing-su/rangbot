using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using Advanced_Combat_Tracker;

namespace Rangbot.ActPlugin;

internal static class ActCombatExports
{
    internal static (Dictionary<string, string?> Encounter, Dictionary<string, Dictionary<string, string?>> Combatants) Read(EncounterData encounter)
    {
        List<CombatantData> allies = encounter.GetAllies();
        Dictionary<string, string?> encounterExports = new(StringComparer.Ordinal);
        Dictionary<string, Dictionary<string, string?>> combatants = new(StringComparer.Ordinal);
        foreach (string key in EncounterData.ExportVariables.Keys)
        {
            try
            {
                encounterExports[key] = IsRollingDps(key) && !allies.All(HasOutgoingDamage)
                    ? "" : EncounterData.ExportVariables[key].GetExportString(encounter, allies, "");
            }
            catch (Exception)
            {
                // A failed ACT extension omits only that export.
            }
        }
        foreach (CombatantData ally in allies)
        {
            Dictionary<string, string?> values = new(StringComparer.Ordinal);
            foreach (string key in CombatantData.ExportVariables.Keys)
            {
                if (key.StartsWith("NAME", StringComparison.Ordinal))
                {
                    // NAME variants require an argument that the snapshot has no way to supply.
                    continue;
                }
                try
                {
                    string? value = IsRollingDps(key) && !HasOutgoingDamage(ally)
                        ? "" : CombatantData.ExportVariables[key].GetExportString(ally, "");
                    values[key] = value?.Replace(double.NaN.ToString(CultureInfo.CurrentCulture), "---");
                }
                catch (Exception)
                {
                    // Other ACT exports remain usable if one extension fails.
                }
            }
            combatants[ally.Name] = values;
        }
        return (encounterExports, combatants);
    }

    private static bool IsRollingDps(string key) => key is "Last10DPS" or "Last30DPS" or "Last60DPS" or "Last180DPS";

    private static bool HasOutgoingDamage(CombatantData ally)
        => ally.Items.ContainsKey(CombatantData.DamageTypeDataOutgoingDamage)
            && ally.Items[CombatantData.DamageTypeDataOutgoingDamage].Items.ContainsKey("All");
}
