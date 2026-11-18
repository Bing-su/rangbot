import { type EncounterDefinition, directions8 } from "$src/content/api";

import { duoTriggers } from "./duo";
import { fatebreakerTriggers } from "./fatebreaker";
import { frostTriggers } from "./frost";
import { oracleTriggers } from "./oracle";
import { futuresSettings } from "./settings";
import { type State, initialApocalypse, initialFrost, initialRelativity } from "./state";

export const encounter = {
  id: "dt-ultimate-futures-rewritten",
  zoneId: "4D6",
  settings: futuresSettings,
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
} satisfies EncounterDefinition<State>;
