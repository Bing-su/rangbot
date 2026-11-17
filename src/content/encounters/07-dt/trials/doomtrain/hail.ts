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

import type { State } from "./encounter";

const centerByCar = { 4: 250, 5: 300 } as const;
const carCenters = Object.values(centerByCar);

function warnSafeSide({ state, event }: RuleContext<"ActorMove", State>) {
  const next = { ...state, hailArmed: false };
  const { hailMoveCount, hailCar, hailLandingSide } = state;
  const y = hailCarCenter(event, carCenters, hailCar === null ? undefined : centerByCar[hailCar]);
  const landing = hailLanding(hailLandingSide, hailMoveCount, y, event);
  if (landing === undefined) {
    return { state: next, diagnostic: "insufficientEvidence" as const };
  }
  const safe = rotate8(landing, 4);
  const durationMs = hailDuration[hailMoveCount];
  return {
    state: { ...next, hailLandingSide: landing },
    alerts: [callout("hail." + safe, { severity: "info", durationMs, countdownMs: durationMs })],
  };
}

const hailTriggers = [
  {
    id: "fourth-car",
    eventKind: "ActionEffect",
    match: { abilityId: ["B24C", "B24F"] },
    updateState: ({ state }) => ({ ...state, hailCar: 4 }),
  },
  {
    id: "fifth-car-cast",
    eventKind: "StartsUsing",
    match: { abilityId: "B253" },
    updateState: ({ state }) => ({ ...state, hailCar: 5 }),
  },
  {
    id: "fifth-car-arrival",
    eventKind: "ActionEffect",
    match: { abilityId: "B257" },
    updateState: ({ state }) => ({ ...state, hailCar: 5 }),
  },
  {
    id: "arcane-revelation",
    eventKind: "StartsUsing",
    match: { abilityId: "B9A7" },
    updateState: ({ state }) => ({
      ...state,
      hailActorId: null,
      findingHailActor: true,
      hailLandingSide: "N",
      hailMoveCount: 4,
    }),
  },
  {
    id: "hail-south",
    eventKind: "ActionEffect",
    match: { abilityId: "B258" },
    suppressMs: 9999000,
    alert: callout("hailSouth", { severity: "info", durationMs: 8000, countdownMs: 8000 }),
  },
  {
    id: "hail-move-count",
    eventKind: "ActionEffect",
    match: { abilityId: hailMoveAbilities },
    updateState: ({ state, event }) => ({
      ...state,
      hailMoveCount: countHailMoves(event.abilityId),
    }),
  },
  {
    id: "hail-actor",
    eventKind: "CombatantMemory",
    match: { change: "Add" },
    condition: ({ state, event }) =>
      state.findingHailActor && event.id.startsWith("4") && memoryNpcId(event) === "4A36",
    updateState: ({ state, world, event }) => ({
      ...state,
      hailActorId: world.actor(event.id).id ?? null,
      findingHailActor: false,
    }),
  },
  {
    id: "hail-rearm",
    eventKind: "StartsUsing",
    match: { abilityId: "B25B" },
    delayMs: 1000,
    postRun: ({ state }) => ({ state: { ...state, hailArmed: true } }),
  },
  {
    id: "hail-movement",
    eventKind: "ActorMove",
    condition: ({ state, event, world }) =>
      state.hailArmed &&
      state.hailActorId !== null &&
      world.actor(state.hailActorId).matches(event.id),
    suppressMs: ({ state }) => hailDuration[state.hailMoveCount],
    postRun: warnSafeSide,
  },
] satisfies EncounterTriggers<State>;

export { hailTriggers };
