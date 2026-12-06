import { castsFrom, defineEncounter, responses } from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";

const cast = castsFrom("Gurangatch", { condition: inCombat });

export const encounter = defineEncounter({
  id: "ew-hunt-gurangatch",
  zoneId: "3C1",
  triggers: [
    cast(
      "left-hammer-slammer",
      "6B65",
      responses.rightThenLeft({ severity: "alarm", speechKey: "global.rightThenLeftSpeech" }),
    ),
    cast(
      "right-hammer-slammer",
      "6B66",
      responses.leftThenRight({ severity: "alarm", speechKey: "global.leftThenRightSpeech" }),
    ),
    cast("bone-shaker", "6B78", responses.aoe()),
  ],
});
