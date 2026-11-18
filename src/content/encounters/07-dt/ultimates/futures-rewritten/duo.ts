import { type EncounterTriggers, callout } from "$src/content/api";

import { crystallizeTriggers } from "./crystallize";
import { darklitTriggers } from "./darklit";
import { oracle } from "./oracle-phase";
import type { State } from "./state";

export const duoTriggers: EncounterTriggers<State> = [
  ...darklitTriggers,
  ...crystallizeTriggers,
  {
    id: "akh-morn-stacks",
    eventKind: "StartsUsing",
    match: { abilityId: "9D6E", source: oracle },
    alert: callout("global.stacks"),
  },
  {
    id: "morn-afah-stack",
    eventKind: "StartsUsing",
    match: { abilityId: "9D70", source: oracle },
    alert: callout("global.stackMarker", { durationMs: 6000 }),
  },
];
