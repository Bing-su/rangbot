import type { EncounterTriggers, RuleContext } from "$src/content/api";

import type { State } from "./state";

export const oracle = "Oracle of Darkness";
export const frost = "Usurper of Frost";

// Mechanic signals are unique to their phase. The action effects also admit a late join.
const phases = new Map<string, NonNullable<State["oracle"]>>([
  ["9D49", "relativity"],
  ["9D4A", "relativity"],
  ["9D4D", "apocalypse"],
  ["9D68", "apocalypse"],
  ["9D36", "darklit"],
  ["9D6D", "darklit"],
  ["9D6A", "crystallize"],
  ["9D28", "done"],
  ["9D72", "done"],
]);
const order = { relativity: 0, apocalypse: 1, darklit: 2, crystallize: 3, done: 4 };
const phaseCasts = ["9D49", "9D4A", "9D4D", "9D68", "9D36", "9D6D", "9D6A", "9D72"] as const;
type Transition = RuleContext<"StartsUsing" | "ActionEffect", State>;

function advancesOracle({ event, state }: Transition) {
  if (event.abilityId === "9D28" && state.oracle !== "crystallize") {
    return false;
  }
  const phase = phases.get(event.abilityId);
  return phase !== undefined && (state.oracle === null || order[phase] > order[state.oracle]);
}

function observeOracle({ event, state }: Transition) {
  return { ...state, oracle: phases.get(event.abilityId) ?? state.oracle };
}

export const oraclePhaseTriggers: EncounterTriggers<State> = [
  {
    id: "oracle-phase-cast",
    eventKind: "StartsUsing",
    match: { abilityId: phaseCasts },
    condition: advancesOracle,
    updateState: observeOracle,
  },
  {
    id: "oracle-phase-hit",
    eventKind: "ActionEffect",
    match: { abilityId: [...phaseCasts, "9D28"] },
    condition: advancesOracle,
    updateState: observeOracle,
  },
];

export const endOracleMechanic = {
  triggerId: ["oracle-phase-cast", "oracle-phase-hit"],
} as const;
