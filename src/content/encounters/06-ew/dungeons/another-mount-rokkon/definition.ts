import { type EncounterDefinition, defineEncounter } from "$src/content/api";

import { actionFor } from "./actions";
import { goraiRules } from "./gorai";
import { mokoRules } from "./moko";
import { ordinaryRules } from "./ordinary";
import { type Settings, settings } from "./settings";
import { shadowRules } from "./shadow";
import { shishioRules } from "./shishio";
import { type State, initialState } from "./state";

export function createEncounter(savage: boolean): ReturnType<typeof defineEncounter> {
  const idFor = actionFor(savage);
  return defineEncounter({
    id: savage ? "ew-dungeon-another-mount-rokkon-savage" : "ew-dungeon-another-mount-rokkon",
    zoneId: savage ? "484" : "483",
    settings,
    initialState,
    triggers: [
      ...ordinaryRules(idFor),
      ...shishioRules(idFor),
      ...goraiRules(idFor),
      ...mokoRules(savage),
      ...shadowRules(idFor),
    ],
  } satisfies EncounterDefinition<State, never, Settings>);
}
