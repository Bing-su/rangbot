import {
  type EncounterDefinition,
  callout,
  castsFrom,
  defineEncounter,
  responses,
} from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";

const source = "Mousse Princess";
const cast = castsFrom(source, { condition: inCombat });
const effects = [
  { effectId: "B18", direction: "awayFromRight" },
  { effectId: "B1A", direction: "awayFromBack" },
  { effectId: "B19", direction: "awayFromLeft" },
  { effectId: "B8E", direction: "awayFromFront" },
];

export const encounter = defineEncounter({
  id: "ew-hunt-mousse-princess",
  zoneId: "3BF",
  triggers: [
    ...effects.map(({ effectId, direction }) => ({
      id: direction,
      eventKind: "GainsEffect" as const,
      match: { effectId, source },
      condition: inCombat,
      alert: callout(direction, { severity: "info", durationMs: 6000 }),
    })),
    cast("banish", "6ABB", responses.tankBuster({ severity: "info" })),
    cast("amorphic-flail", "6AB9", callout("global.outOfMelee", { severity: "info" })),
  ],
} satisfies EncounterDefinition);
