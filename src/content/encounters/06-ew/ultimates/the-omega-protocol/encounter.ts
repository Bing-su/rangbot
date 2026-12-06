import { defineEncounter, matchTable } from "$src/content/api";

import { alphaOmegaTriggers, initialAlphaOmega } from "./alpha-omega";
import { beetleTriggers, initialBeetle } from "./beetle";
import { dynamisTriggers, enterDynamis, initialDynamis } from "./dynamis";
import { helloWorldTriggers, initialHelloWorld } from "./hello-world";
import { initialPartySynergy, synergyTriggers } from "./party-synergy";
import { settings } from "./settings";
import type { Definition, Phase, State } from "./state";

const castPhases = matchTable<Phase>("abilityId", [
  ["7B40", "p2"],
  ["8014", "sigma"],
  ["8015", "omega"],
]);
const effectPhases = matchTable<Phase>("abilityId", [
  ["7BFD", "p1"],
  ["7B13", "p3"],
  ["7B47", "p4"],
  ["7B7C", "delta"],
  ["7F72", "p6"],
]);

function moveToPhase(state: Readonly<State>, phase: Phase | undefined): State {
  if (phase === undefined || phase === state.phase) {
    return state;
  }
  return {
    ...state,
    phase,
    dynamis: enterDynamis(state, phase),
    helloWorld: { ...state.helloWorld, monitors: [] },
  };
}

export const encounter = defineEncounter({
  id: "ew-ultimate-the-omega-protocol",
  zoneId: "462",
  settings,
  initialState: (): State => ({
    phase: "p1",
    markerOffset: null,
    beetle: initialBeetle(),
    partySynergy: initialPartySynergy(),
    helloWorld: initialHelloWorld(),
    dynamis: initialDynamis(),
    alphaOmega: initialAlphaOmega(),
  }),
  triggers: [
    {
      id: "phase-cast",
      eventKind: "StartsUsing",
      match: { abilityId: castPhases.keys },
      updateState: ({ event, state }) => moveToPhase(state, castPhases.get(event.abilityId)),
    },
    {
      id: "phase-effect",
      eventKind: "ActionEffect",
      match: { abilityId: effectPhases.keys },
      suppressMs: 20000,
      updateState: ({ event, state }) => moveToPhase(state, effectPhases.get(event.abilityId)),
    },
    {
      id: "headmarker-offset",
      eventKind: "headMarker",
      condition: ({ state }) => state.markerOffset === null,
      updateState: ({ event, state }) => ({
        ...state,
        markerOffset: Number.parseInt(event.markerId, 16) - 0x17,
      }),
    },
    ...beetleTriggers,
    ...synergyTriggers,
    ...helloWorldTriggers,
    ...dynamisTriggers,
    ...alphaOmegaTriggers,
  ],
} satisfies Definition);
