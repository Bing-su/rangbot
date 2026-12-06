import {
  type EncounterDefinition,
  callout,
  castsFrom,
  defineEncounter,
  responses,
} from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";

const cast = castsFrom("Ker", { condition: inCombat });

export const encounter = defineEncounter({
  id: "ew-hunt-ker",
  zoneId: ["3BC", "3BD", "3BE", "3BF", "3C0", "3C1"],
  rootActor: (event) => (event.kind === "StartsUsing" ? event.sourceId : undefined),
  triggers: [
    cast("heliovoid", "6BF4", callout("global.outOfMelee", { severity: "info" })),
    cast("ancient-blizzard-iii", "6BF5", callout("global.getUnder", { severity: "info" })),
    cast("eternal-damnation", "6BFF", callout("global.lookAway", { severity: "info" })),
    cast("ancient-holy", "6BFE", callout("global.getOut")),
    cast("fore-interment", "6BF9", responses.getBehind()),
    cast("rear-interment", "6BFA", callout("global.goFront")),
    cast("right-interment", "6BFB", responses.goLeft()),
    cast("left-interment", "6BFC", responses.goRight()),
  ],
} satisfies EncounterDefinition);
