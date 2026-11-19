import { type EncounterDefinition, defineEncounter } from "$src/content/api";

import { angelsTriggers } from "./angels";
import { fafnirTriggers } from "./fafnir";
import { prisheTriggers } from "./prishe";
import { shadowTriggers } from "./shadow";
import { type State, initialState } from "./state";

export const encounter = defineEncounter({
  id: "dt-alliance-jeuno-first-walk",
  zoneId: "4E0",
  initialState,
  triggers: [...prisheTriggers, ...fafnirTriggers, ...angelsTriggers, ...shadowTriggers],
} satisfies EncounterDefinition<State>);
