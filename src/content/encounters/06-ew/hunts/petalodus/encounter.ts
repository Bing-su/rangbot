import {
  type EncounterDefinition,
  type RuleContext,
  callout,
  castsFrom,
  defineEncounter,
  responses,
} from "$src/content/api";
import { markerTarget } from "$src/content/encounters/06-ew/hunts/marker-target";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";

const source = "Petalodus";
const cast = castsFrom(source, { condition: inCombat });

function waterga(context: RuleContext<"StartsUsing">) {
  const relation = markerTarget(context);
  if (relation === "self") {
    return { alerts: [callout("waterOnYou", { severity: "alarm" })] };
  }
  return {
    alerts: [callout(relation === "other" ? "waterOther" : "waterUnknown")],
  };
}

export const encounter = defineEncounter({
  id: "ew-hunt-petalodus",
  zoneId: "3C1",
  triggers: [
    cast("marine-mayhem", "69B7", responses.interrupt()),
    cast("tidal-guillotine", "69BC", callout("global.getOut")),
    cast("ancient-blizzard", "69BD", callout("global.awayFromFront")),
    {
      id: "waterga-iv",
      eventKind: "StartsUsing",
      match: { abilityId: "69BB", source },
      condition: inCombat,
      postRun: waterga,
    },
  ],
} satisfies EncounterDefinition);
