import { type EncounterTriggers, callout, responses } from "$src/content/api";

import { apocalypseTriggers } from "./apocalypse";
import { oracle, oraclePhaseTriggers } from "./oracle-phase";
import { relativityTriggers } from "./relativity";
import type { State } from "./state";

export const oracleTriggers = [
  ...oraclePhaseTriggers,
  ...relativityTriggers,
  ...apocalypseTriggers,
  {
    id: "shockwave-pulsar",
    eventKind: "StartsUsing",
    match: { abilityId: "9D5A", source: oracle },
    response: responses.bigAoe(),
  },
  {
    id: "black-halo",
    eventKind: "StartsUsing",
    match: { abilityId: "9D62", source: oracle },
    postRun: ({ event, world }) => {
      if (world.player.matches(event.targetId)) {
        return { alerts: [callout("haloCleaveOnYou")] };
      }
      const role = world.player.role();
      if (role === "tank" && event.target !== "") {
        return { alerts: [callout("haloCleaveOnTarget", { values: { target: event.target } })] };
      }
      const key =
        role === "healer" || role === "dps" ? "global.avoidTankCleave" : "global.sharedTankBuster";
      return { alerts: [callout(key, { severity: "info" })] };
    },
  },
  {
    id: "memorys-end",
    eventKind: "StartsUsing",
    match: { abilityId: "9D6C", source: oracle },
    delayMs: 5000,
    response: responses.bigAoe(),
  },
] satisfies EncounterTriggers<State>;
