import {
  type EncounterDefinition,
  type RuleContext,
  callout,
  defineEncounter,
} from "$src/content/api";
import { markerTarget } from "$src/content/encounters/06-ew/hunts/marker-target";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";

function missile(context: RuleContext<"StartsUsing">) {
  const { event } = context;
  const relation = markerTarget(context);
  const keys =
    event.abilityId === "6B7D"
      ? { self: "missileOnYou", other: "missileOther", unknown: "missileUnknown" }
      : { self: "ringOnYou", other: "ringOther", unknown: "ringUnknown" };
  if (relation === "self") {
    return { alerts: [callout(keys.self, { severity: "alarm" })] };
  }
  return {
    alerts: [callout(relation === "other" ? keys.other : keys.unknown)],
  };
}

export const encounter = defineEncounter({
  id: "ew-hunt-minerva",
  zoneId: "3BE",
  triggers: [
    {
      id: "ballistic-missile",
      eventKind: "StartsUsing",
      match: { abilityId: ["6B7D", "6B7E"], source: "Minerva" },
      condition: inCombat,
      postRun: missile,
    },
  ],
} satisfies EncounterDefinition);
