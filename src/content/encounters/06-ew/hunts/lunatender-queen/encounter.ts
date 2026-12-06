import { callout, castsFrom, defineEncounter } from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";

const cast = castsFrom("Lunatender Queen", { condition: inCombat });

export const encounter = defineEncounter({
  id: "ew-hunt-lunatender-queen",
  zoneId: "3BF",
  triggers: [
    cast("out", ["6AE5", "6AEA"], callout("global.getOut")),
    cast("under", ["6AE4", "6AEB"], callout("global.getUnder", { severity: "info" })),
    cast("avert-your-eyes", "6AE3", callout("global.lookAway", { severity: "info" })),
    cast("avert-your-eyes-whim", "6AE9", callout("lookTowards", { severity: "info" })),
    cast("999000-needles", "6AE6", callout("global.outOfMelee", { severity: "info" })),
  ],
});
