import {
  type Direction8,
  type EncounterTrigger,
  type EncounterTriggers,
  callout,
} from "$src/content/api";
import { replicaPoint, replicaRequest } from "$src/content/encounters/07-dt/raids/replica-position";

import { isCardinal, replicaDirection, twilightSafe } from "./replicas";
import type { Cleave, State } from "./state";

function midnightAlert(cardinals: boolean | null, adds: State["midnightFirst"], mech: string) {
  if (cardinals === null || adds === null) {
    return callout(`starMechanic${mech}`);
  }
  return callout("midnightCombo", {
    values: { safe: cardinals === (adds === "wings") ? "Cardinals" : "Intercards", adds, mech },
  });
}

export const sabbaths = [
  {
    id: "twilight-collect",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: ["11D6", "11D7", "11D8", "11D9"] },
    condition: ({ state }) => state.phase === "twilight" && !state.twilightResolved,
    updateState: ({ state, event, world }) => {
      const actor = world.actor(event.id);
      if (actor.id === undefined || state.twilightCleaves.some(({ id }) => actor.matches(id))) {
        return state;
      }
      const cleave: Cleave = {
        id: actor.id,
        generation: actor.generation ?? null,
        first: event.param1 === "11D6" || event.param1 === "11D8",
        side: event.param1 === "11D6" || event.param1 === "11D7" ? "right" : "left",
      };
      return { ...state, twilightCleaves: [...state.twilightCleaves, cleave] };
    },
  },
  {
    id: "twilight-directions",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: ["11D6", "11D7", "11D8", "11D9"] },
    capture: ({ state, nowMs }) => ({ sequence: state.sabbathSequence, dueAtMs: nowMs + 100 }),
    condition: ({ state }) =>
      state.phase === "twilight" && !state.twilightResolved && state.twilightCleaves.length === 4,
    delayMs: 100,
    suppressMs: 1000,
    guard: ({ state, capture }) =>
      state.phase === "twilight" &&
      state.sabbathSequence === capture.sequence &&
      !state.twilightResolved,
    request: ({ state, world }) => replicaRequest(state.twilightCleaves, world),
    task: {
      key: () => "twilight",
      cancelOn: {
        on: { eventKind: "StartsUsing", match: { abilityId: ["9610", "9612"] } },
        matches: () => true,
      },
    },
    postRun: ({ state, world, query, capture }) => {
      const placed: (Cleave & { direction: Direction8 })[] = [];
      for (const cleave of state.twilightCleaves) {
        const point = replicaPoint(cleave, world, query);
        const direction = point === undefined ? undefined : replicaDirection(point);
        if (direction !== undefined) {
          placed.push({ ...cleave, direction });
        }
      }
      const first = twilightSafe(placed, true);
      const second = twilightSafe(placed, false);
      const next = {
        ...state,
        twilightResolved: true,
        twilightCleaves: [],
        twilightSecond: second ?? null,
      };
      const expiresAtMs = capture.dueAtMs + 9000;
      if (first === undefined || second === undefined) {
        return {
          state: next,
          diagnostic: "insufficientEvidence",
          alerts: [callout("twilightBait", { expiresAtMs })],
        };
      }
      return {
        state: next,
        alerts: [callout("twilightSequence", { expiresAtMs, values: { first, second } })],
      };
    },
  } satisfies EncounterTrigger<State, { sequence: number; dueAtMs: number }>,
  {
    id: "midnight-first",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: ["11D1", "11D3"] },
    capture: ({ state, event, world }) => ({
      sequence: state.sabbathSequence,
      generation: world.actor(event.id).generation ?? null,
    }),
    condition: ({ state }) => state.phase === "midnight",
    delayMs: 500,
    suppressMs: 1000,
    guard: ({ state, capture }) =>
      state.phase === "midnight" && state.sabbathSequence === capture.sequence,
    request: ({ event, world, capture }) =>
      replicaRequest(
        [
          {
            id: event.id,
            generation: capture.generation,
          },
        ],
        world,
      ),
    postRun: ({ state, event, world, query, capture }) => {
      const point = replicaPoint(
        {
          id: event.id,
          generation: capture.generation,
        },
        world,
        query,
      );
      const direction = point === undefined ? undefined : replicaDirection(point);
      if (direction === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return {
        state: {
          ...state,
          midnightCardinalsFirst: isCardinal(direction),
          midnightFirst: event.param1 === "11D3" ? "wings" : "gun",
        },
      };
    },
  } satisfies EncounterTrigger<State, { sequence: number; generation: number | null }>,
  {
    id: "midnight-second",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: ["11D2", "11D4"] },
    condition: ({ state }) => state.phase === "midnight",
    capture: ({ state }) => ({ sequence: state.sabbathSequence }),
    delayMs: 500,
    suppressMs: 1000,
    guard: ({ state, capture }) =>
      state.phase === "midnight" && state.sabbathSequence === capture.sequence,
    postRun: ({ state, event }) => ({
      state: { ...state, midnightSecond: event.param1 === "11D4" ? "wings" : "gun" },
    }),
  } satisfies EncounterTrigger<State, { sequence: number }>,
  {
    id: "midnight-first-burst",
    eventKind: "StartsUsing",
    match: { abilityId: ["962B", "962C"], source: "Wicked Thunder" },
    delayMs: 200,
    postRun: ({ state, event }) => ({
      alerts: [
        midnightAlert(
          state.midnightCardinalsFirst,
          state.midnightFirst,
          event.abilityId === "962B" ? "partners" : "spread",
        ),
      ],
    }),
  },
  {
    id: "midnight-second-burst",
    eventKind: "ActionEffect",
    match: { abilityId: ["962B", "962C"], source: "Wicked Thunder" },
    suppressMs: 1000,
    postRun: ({ state, event }) => ({
      alerts: [
        midnightAlert(
          state.midnightCardinalsFirst === null ? null : !state.midnightCardinalsFirst,
          state.midnightSecond,
          event.abilityId === "962B" ? "spread" : "partners",
        ),
      ],
    }),
  },
] satisfies EncounterTriggers<State>;
