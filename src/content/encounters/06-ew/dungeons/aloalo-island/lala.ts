import {
  type EncounterTriggers,
  type RelativeDirection,
  callout,
  isYou,
  matchTable,
  onCast,
  responses,
} from "$src/content/api";

import type { State, Turn } from "./state";

const source = "Lala";
const blightCasts = matchTable<RelativeDirection>("abilityId", [
  ["886F", "right"],
  ["8870", "left"],
  ["8871", "back"],
  ["8872", "front"],
]);
const analysisEffects = new Map<string, RelativeDirection>([
  ["E8E", "front"],
  ["E8F", "back"],
  ["E90", "right"],
  ["E91", "left"],
]);
const marchEffects = new Map<string, RelativeDirection>([
  ["E83", "front"],
  ["E84", "back"],
  ["E85", "left"],
  ["E86", "right"],
]);
const turns = {
  cw: { front: "right", right: "back", back: "left", left: "front" },
  ccw: { front: "left", left: "back", back: "right", right: "front" },
} as const;

function rotate(direction: RelativeDirection, turn: Turn | null): RelativeDirection {
  return turn === null ? direction : turns[turn][direction];
}

export const lala = [
  {
    id: "lala-rotation",
    eventKind: "headMarker",
    match: { markerId: ["01E4", "01E5"], target: source },
    updateState: ({ state, event }) => ({
      ...state,
      bossTurn: event.markerId === "01E4" ? "cw" : "ccw",
    }),
  },
  {
    id: "player-rotation",
    eventKind: "headMarker",
    match: { markerId: ["01ED", "01EE"] },
    condition: isYou,
    updateState: ({ state, event }) => ({
      ...state,
      playerTurn: event.markerId === "01ED" ? "cw" : "ccw",
    }),
  },
  onCast("inferno-theorem", { abilityId: "887F", source }, responses.aoe()),
  {
    id: "arcane-blight-open",
    eventKind: "StartsUsing",
    match: { abilityId: blightCasts.keys, source },
    updateState: ({ state, event }) => ({
      ...state,
      blightSafe: blightCasts.get(event.abilityId) ?? null,
    }),
  },
  {
    id: "arcane-blight",
    eventKind: "StartsUsing",
    match: { abilityId: "8873", source },
    delayMs: 1000,
    postRun: ({ state }) => {
      const safe = state.blightSafe;
      const warning =
        safe === null
          ? callout("safeZone")
          : callout("blightDirection", { values: { direction: rotate(safe, state.bossTurn) } });
      return {
        state: { ...state, blightSafe: null, bossTurn: null },
        alerts: [warning],
      };
    },
  },
  {
    id: "analysis",
    eventKind: "GainsEffect",
    match: { effectId: ["E8E", "E8F", "E90", "E91"], source },
    condition: isYou,
    delayMs: 500,
    suppressMs: 12000,
    postRun: ({ state, event }) => {
      const direction = analysisEffects.get(event.effectId);
      if (direction === undefined) {
        return {};
      }
      return {
        state: { ...state, playerTurn: null },
        alerts: [callout(`faceLala.${rotate(direction, state.playerTurn)}`, { durationMs: 8000 })],
      };
    },
  },
  onCast(
    "floral-figure",
    { abilityId: "8880", source },
    callout("seedsDonuts", { severity: "info" }),
  ),
  onCast(
    "faunal-figure",
    { abilityId: "8882", source },
    callout("armadilloAoes", { severity: "info" }),
  ),
  onCast(
    "constructive-figure",
    { abilityId: "8884", source },
    callout("treeLines", { severity: "info" }),
  ),
  onCast("strategic-strike", { abilityId: "887E", source }, responses.tankBuster()),
  {
    id: "calculated-trajectory",
    eventKind: "GainsEffect",
    match: { effectId: ["E83", "E84", "E85", "E86"] },
    condition: isYou,
    delayMs: 3000,
    postRun: ({ state, event }) => {
      const direction = marchEffects.get(event.effectId);
      if (direction === undefined) {
        return {};
      }
      return {
        state: { ...state, playerTurn: null },
        alerts: [callout(`march.${rotate(direction, state.playerTurn)}`, { durationMs: 7000 })],
      };
    },
  },
] satisfies EncounterTriggers<State>;
