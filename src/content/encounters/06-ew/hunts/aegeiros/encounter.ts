import { callout, castsFrom, defineEncounter } from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";

const cast = castsFrom("Aegeiros", { condition: inCombat });

export const encounter = defineEncounter({
  id: "ew-hunt-aegeiros",
  zoneId: "3BE",
  triggers: [
    cast("leafstorm", "6C3C", callout("outAndBehind", { severity: "alarm" })),
    cast("backhand-blow", "6C40", callout("getFront")),
  ],
});
