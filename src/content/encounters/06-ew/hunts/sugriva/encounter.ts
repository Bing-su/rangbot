import {
  type EncounterDefinition,
  callout,
  castsFrom,
  defineEncounter,
  responses,
} from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";

const cast = castsFrom("Sugriva", { condition: inCombat });

export const encounter = defineEncounter({
  id: "ew-hunt-sugriva",
  zoneId: "3BD",
  rootActor: (event) => (event.kind === "StartsUsing" ? event.sourceId : undefined),
  triggers: [
    cast("spark", "6A55", callout("global.getIn")),
    cast("scythe-tail", "6A56", callout("global.getOut")),
    cast("twister", "6A53", callout("knockbackStack", { severity: "info" })),
    cast("butcher", "6A57", responses.tankCleave()),
    cast("rock-throw", "6A59", responses.getBehind()),
    cast("crosswind", "6A5B", responses.aoe()),
  ],
} satisfies EncounterDefinition);
