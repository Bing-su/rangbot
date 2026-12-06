import {
  bearingRadians,
  callout,
  direction8,
  hasCoordinate,
  isCardinal,
  isYou,
  memoryNumber,
} from "$src/content/api";

import type { Trigger } from "./settings";
import { type Palladion, athena, markerId } from "./state";

const numbers = new Map([
  [0x0150, 1],
  [0x0151, 2],
  [0x0152, 3],
  [0x0153, 4],
  [0x01b5, 5],
  [0x01b6, 6],
  [0x01b7, 7],
  [0x01b8, 8],
]);
const center = { x: 100, y: 100 };
const anthropos = "Anthropos";
const baitPairs = [
  [5, 7],
  [6, 8],
  [1, 3],
  [2, 4],
] as const;

function flameDelay(state: Readonly<Palladion>, round: number) {
  if (state.order.length !== 8) {
    return 1;
  }
  const intercardinals = state.order.flatMap((id, index) => {
    const direction = state.candidates[id];
    return direction !== undefined && !isCardinal(direction) ? [index + 1] : [];
  });
  const next = intercardinals[round];
  const previous = round === 0 ? 0 : intercardinals[round - 1];
  return next === undefined || previous === undefined ? 1 : next - previous;
}

function flameCue(state: Readonly<Palladion>, phase: number) {
  const pair = baitPairs[phase];
  if (pair === undefined) {
    return [];
  }
  const delay = flameDelay(state, phase);
  const durationMs = (phase === 0 ? 5500 : 2500) + 3000 * (delay - 1);
  const values = { first: pair[0], second: pair[1], delay };
  const info = callout("whiteFlameGroup", { severity: "info", durationMs, values });
  if (state.number !== pair[0] && state.number !== pair[1]) {
    return [info];
  }
  return [callout("whiteFlamePersonal", { durationMs, values: { delay } }), info];
}

export const palladionTriggers = [
  {
    id: "palladion-number",
    eventKind: "headMarker",
    condition: isYou,
    postRun: ({ state, event }) => {
      const marker = markerId(state, event.markerId);
      const number = marker === undefined ? undefined : numbers.get(marker);
      if (number === undefined) {
        return {};
      }
      return {
        state: { ...state, palladion: { ...state.palladion, number } },
        alerts: [callout("limitCut", { durationMs: 20000, values: { number } })],
      };
    },
  },
  {
    id: "palladion-clone",
    eventKind: "AddedCombatant",
    match: { npcNameId: "12378" },
    updateState: ({ state, event, world }) => {
      const { x, y } = event;
      const id = world.actor(event.id).id;
      if (
        id === undefined ||
        !hasCoordinate(x) ||
        !hasCoordinate(y) ||
        Math.abs(Math.hypot(x - 100, y - 100) - 10) >= 0.25
      ) {
        return state;
      }
      const bearing = bearingRadians(center, { x, y });
      if (bearing === undefined) {
        return state;
      }
      return {
        ...state,
        palladion: {
          ...state.palladion,
          candidates: { ...state.palladion.candidates, [id]: direction8(bearing) },
        },
      };
    },
  },
  {
    id: "palladion-jumps",
    eventKind: "ActionEffect",
    match: { abilityId: "82F3", source: athena },
    condition: ({ state }) => !state.palladion.jumps,
    updateState: ({ state }) => ({ ...state, palladion: { ...state.palladion, jumps: true } }),
  },
  {
    id: "palladion-model-status",
    eventKind: "CombatantMemory",
    condition: ({ state, event }) =>
      state.palladion.jumps &&
      state.palladion.order.length < 8 &&
      memoryNumber(event, "ModelStatus") === 16384,
    updateState: ({ state, event, world }) => {
      const id = world.actor(event.id).id;
      const { palladion } = state;
      if (
        id === undefined ||
        palladion.candidates[id] === undefined ||
        palladion.order.includes(id)
      ) {
        return state;
      }
      return { ...state, palladion: { ...palladion, order: [...palladion.order, id] } };
    },
  },
  {
    id: "palladion-initial-flame",
    eventKind: "StartsUsing",
    match: { abilityId: "82F5", source: athena },
    delayMs: 2000,
    task: { policy: "keepPending", cancelOn: { triggerId: "athena-phase" } },
    postRun: ({ state }) => ({ alerts: flameCue(state.palladion, 0) }),
  },
  {
    id: "palladion-follow-up-flame",
    eventKind: "ActionExecution",
    match: { abilityId: "82EF", source: anthropos },
    condition: ({ state }) => state.phase === "palladion" && state.palladion.hits < 3,
    postRun: ({ state }) => {
      const hits = state.palladion.hits + 1;
      return {
        state: { ...state, palladion: { ...state.palladion, hits } },
        alerts: flameCue(state.palladion, hits),
      };
    },
  },
] satisfies readonly Trigger[];
