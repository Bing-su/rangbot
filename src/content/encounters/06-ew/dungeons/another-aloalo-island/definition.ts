import { type EncounterDefinition, defineEncounter } from "$src/content/api";

import { actionFor } from "./actions";
import { ketudukeRules } from "./ketuduke";
import { lalaRules } from "./lala";
import { ordinaryRules } from "./ordinary";
import { reloadRules } from "./reload";
import { type State, initialState } from "./state";
import { staticeRules } from "./statice";
import { trashRules } from "./trash";

export function createEncounter(savage: boolean): ReturnType<typeof defineEncounter> {
  const idFor = actionFor(savage);
  return defineEncounter({
    id: savage ? "ew-dungeon-another-aloalo-island-savage" : "ew-dungeon-another-aloalo-island",
    zoneId: savage ? "49C" : "49B",
    initialState,
    triggers: [
      ...ordinaryRules(idFor),
      ...trashRules(idFor, savage),
      ...ketudukeRules(savage),
      ...lalaRules(idFor),
      ...reloadRules(idFor),
      ...staticeRules(idFor),
    ],
  } satisfies EncounterDefinition<State>);
}
