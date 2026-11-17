import {
  type EncounterTriggers,
  type RuleContext,
  callout,
  memoryNpcId,
  rotate8,
} from "$src/content/api";
import {
  countHailMoves,
  hailCarCenter,
  hailDuration,
  hailLanding,
  hailMoveAbilities,
} from "$src/content/encounters/07-dt/trials/doomtrain-geometry";

import type { State } from "./state";

const centerByCar: Readonly<Partial<Record<State["phase"], number>>> = { car4: 250, car6: 350 };
const carCenters = Object.values(centerByCar);

function hailWarning({ state, event }: RuleContext<"ActorMove", State>) {
  const next = { ...state, hailArmed: false };
  const { phase, hailMoves } = state;
  const y = hailCarCenter(event, carCenters, centerByCar[phase]);
  const landing = hailLanding(state.hailLanding, hailMoves, y, event);
  if (landing === undefined) {
    return { state: next, diagnostic: "insufficientEvidence" as const };
  }
  const durationMs = hailDuration[hailMoves];
  return {
    state: { ...next, hailLanding: landing },
    alerts: [
      callout("hailSafe", {
        severity: "info",
        durationMs,
        values: { side: rotate8(landing, 4) },
      }),
    ],
  };
}

const hailTriggers = [
  {
    id: "arcane-revelation",
    eventKind: "StartsUsing",
    match: { abilityId: "B9A7" },
    updateState: ({ state }) => ({
      ...state,
      hailActorId: null,
      findingHailActor: true,
      hailLanding: "N",
    }),
  },
  {
    id: "hail-move-count",
    eventKind: "ActionEffect",
    match: { abilityId: hailMoveAbilities },
    updateState: ({ state, event }) => ({
      ...state,
      hailMoves: countHailMoves(event.abilityId),
    }),
  },
  {
    id: "hail-actor",
    eventKind: "CombatantMemory",
    match: { change: "Add" },
    condition: ({ state, event }) =>
      state.findingHailActor && event.id.startsWith("4") && memoryNpcId(event) === "4A36",
    updateState: ({ state, event }) => ({
      ...state,
      findingHailActor: false,
      hailActorId: event.id,
    }),
  },
  {
    id: "hail-stacks",
    eventKind: "ActionEffect",
    match: { abilityId: "B292" },
    updateState: ({ state }) => ({ ...state, hailArmed: true }),
  },
  {
    id: "hail-movement",
    eventKind: "ActorMove",
    condition: ({ state, event, world }) =>
      state.hailArmed &&
      state.hailActorId !== null &&
      world.actor(state.hailActorId).matches(event.id),
    suppressMs: ({ state }) => hailDuration[state.hailMoves],
    postRun: hailWarning,
  },
] satisfies EncounterTriggers<State>;

export { hailTriggers };
