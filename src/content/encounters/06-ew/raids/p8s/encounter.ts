import { type EncounterDefinition, callout, defineEncounter } from "$src/content/api";

import { doorTriggers } from "./door";
import { finalTriggers } from "./final";
import { type State, initialState } from "./state";

// At the opening Aioniopyr sync, cactbot's first eligible auto cue silently starts
// a 20s suppression window. The first visible reminder is eight seconds before auto-50917.
const [firstVisibleAutoCue, ...laterAutoCues] = [
  50917, 50948, 51069, 51740, 51771, 51801, 52163, 52193, 52314, 52344, 53050, 53080, 53202,
];

export const encounter = defineEncounter({
  id: "ew-raid-p8s",
  zoneId: "440",
  initialState,
  triggers: [
    {
      id: "tank-autos",
      on: {
        kind: "timelineCue",
        eventId: [
          `final/main/auto-${firstVisibleAutoCue}`,
          ...laterAutoCues.map((stamp) => `final/main/auto-${stamp}`),
        ],
        beforeMs: 8000,
        suppressMs: 20000,
      },
      condition: ({ state }) => state.final,
      alert: callout("tankAutos"),
    },
    ...doorTriggers,
    ...finalTriggers,
  ],
} satisfies EncounterDefinition<State>);
