import { type EncounterDefinition, defineEncounter } from "$src/content/api";

import { caloricTriggers } from "./caloric";
import { classicalTriggers } from "./classical";
import { common, lifecycleTriggers } from "./common";
import { engravementTriggers } from "./engravement";
import { gaiaochosTriggers } from "./gaiaochos";
import { palladionTriggers } from "./palladion";
import { pangenesisTriggers } from "./pangenesis";
import { type Settings, settings } from "./settings";
import { type State, initialState } from "./state";
import { superchainTriggers } from "./superchain";
import { tankCleaves } from "./tank-cleaves";
import { wings } from "./wings";

export const encounter = defineEncounter({
  id: "ew-raid-p12s",
  zoneId: "482",
  settings,
  initialState,
  triggers: [
    ...lifecycleTriggers,
    ...common,
    ...tankCleaves,
    ...engravementTriggers,
    ...superchainTriggers,
    ...wings,
    ...palladionTriggers,
    ...gaiaochosTriggers,
    ...caloricTriggers,
    ...classicalTriggers,
    ...pangenesisTriggers,
  ],
} satisfies EncounterDefinition<State, never, Settings>);
