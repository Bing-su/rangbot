import {
  type EncounterDefinition,
  callout,
  castsFrom,
  defineEncounter,
  responses,
} from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";

const cast = castsFrom("Fan Ail", { condition: inCombat });

export const encounter = defineEncounter({
  id: "ew-hunt-fan-ail",
  zoneId: "3C0",
  rootActor: (event) => (event.kind === "StartsUsing" ? event.sourceId : undefined),
  triggers: [
    cast("cyclone-wing", "6AF4", responses.aoe()),
    cast("plummet", "6AF2", callout("global.awayFromFront")),
    cast("divebomb", "6AED", callout("global.awayFromFront")),
    cast("death-sentence", "6AF3", responses.tankBuster({ severity: "info" })),
  ],
} satisfies EncounterDefinition);
