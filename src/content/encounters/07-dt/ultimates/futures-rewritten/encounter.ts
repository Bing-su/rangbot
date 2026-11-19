import { defineEncounter, directions8 } from "$src/content/api";

import { duoTriggers } from "./duo";
import { fatebreakerTriggers } from "./fatebreaker";
import { frostTriggers } from "./frost";
import { oracleTriggers } from "./oracle";
import { type Definition, settings } from "./settings";
import { type State, initialApocalypse, initialFrost, initialRelativity } from "./state";

export const encounter = defineEncounter({
  id: "dt-ultimate-futures-rewritten",
  zoneId: "4D6",
  settings,
  initialState: (): State => ({
    utopian: null,
    concealSafe: directions8,
    placements: {},
    faithTethers: null,
    frost: initialFrost(),
    oracle: null,
    relativity: initialRelativity(),
    apocalypse: initialApocalypse(),
    darklit: { chains: [], stacks: [] },
    crystallize: { effects: {}, hourglasses: {}, purple: [], tidal: [], startShown: false },
  }),
  triggers: [...fatebreakerTriggers, ...frostTriggers, ...oracleTriggers, ...duoTriggers],
} satisfies Definition);
