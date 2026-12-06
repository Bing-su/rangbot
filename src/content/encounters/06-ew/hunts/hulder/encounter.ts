import { callout, castsFrom, defineEncounter, responses } from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";

const cast = castsFrom("Hulder", { condition: inCombat });

export const encounter = defineEncounter({
  id: "ew-hunt-hulder",
  zoneId: "3BC",
  triggers: [
    cast("lay-of-mislaid-memory", "69C1", callout("global.awayFromFront", { severity: "info" })),
    cast("tempestuous-wrath", "69C3", callout("followCharge", { severity: "info" })),
    cast("rotting-elegy", "69C4", callout("global.getUnder")),
    cast("storm-of-color", "69C6", responses.tankBuster({ severity: "info" })),
    cast("ode-to-lost-love", "69C5", responses.aoe()),
  ],
});
