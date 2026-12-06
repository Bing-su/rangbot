import { callout, castsFrom, defineEncounter, responses } from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";

const cast = castsFrom("Ophioneus", { condition: inCombat });

export const encounter = defineEncounter({
  id: "ew-hunt-ophioneus",
  zoneId: "3C1",
  triggers: [
    cast("scratch", "6AD4", responses.tankBuster({ severity: "info" })),
    cast("right-maw", "6AD6", responses.goLeft()),
    cast("left-maw", "6AD7", responses.goRight()),
    cast("pyric-circle", "6AD8", callout("global.getUnder", { severity: "info" })),
    cast("pyric-burst", "6AD9", callout("global.getOut")),
    cast("leaping-pyric-circle", "6ACD", callout("followJump", { speechKey: "followJumpSpeech" })),
    cast("leaping-pyric-burst", "6ACE", callout("awayFromJump")),
  ],
});
