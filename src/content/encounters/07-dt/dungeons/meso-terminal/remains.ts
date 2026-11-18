import {
  type EncounterTriggers,
  type Point2,
  callout,
  direction8,
  headingBearingRadians,
  responses,
} from "$src/content/api";

import type { State } from "./encounter";

export type RemainsState = {
  bombardment: "beforeStorm" | "afterStorm" | "done";
  bombardmentSide: "W" | "E" | null;
  diagonal: "NE-SW" | "NW-SE" | null;
  orthogonal: "north" | "south" | "vertical" | null;
};

const remains = "Immortal Remains";
const preservedTerrors = { bnpcId: 18624, maxAgeMs: 1000, timeoutMs: 1000 };

function northTerrorSide(terrors: readonly Point2[]): "W" | "E" | null {
  const sides = new Set<"W" | "E">();
  for (const { x, y } of terrors) {
    const absX = Math.round(Math.abs(x));
    const row = Math.round(y);
    if ((absX === 10 && row === -13) || (absX === 17 && row === -12)) {
      sides.add(x < 0 ? "W" : "E");
    }
  }
  return sides.size === 1 ? ([...sides][0] ?? null) : null;
}

export const remainsTriggers = [
  {
    id: "recollection",
    eventKind: "StartsUsing",
    match: { abilityId: "AB31", source: remains },
    response: responses.aoe(),
  },
  {
    id: "memory-of-the-storm",
    eventKind: "StartsUsing",
    match: { abilityId: "AB2D", source: remains },
    updateState: ({ state }) =>
      state.bombardment === "beforeStorm" ? { ...state, bombardment: "afterStorm" } : state,
    alert: callout("global.stackMarker"),
  },
  {
    id: "memory-of-the-pyre",
    eventKind: "StartsUsing",
    match: { abilityId: "AB30", source: remains },
    response: responses.tankBuster(),
  },
  {
    id: "turmoil",
    eventKind: "ActionEffect",
    match: { abilityId: ["AB26", "AB27"], source: remains },
    postRun: ({ event }) => ({
      alerts: [callout(event.abilityId === "AB26" ? "direction.E" : "direction.W")],
    }),
  },
  {
    id: "first-bombardment-collect",
    eventKind: "GainsEffect",
    match: { effectId: "9F8" },
    condition: ({ state }) => state.bombardment === "afterStorm",
    guard: ({ state }) => state.bombardment === "afterStorm",
    suppressMs: 1000,
    request: () => preservedTerrors,
    postRun: ({ query, state }) => ({
      state: {
        ...state,
        bombardmentSide: query?.kind === "positions" ? northTerrorSide(query.positions) : null,
      },
    }),
  },
  {
    id: "first-bombardment",
    eventKind: "GainsEffect",
    match: { effectId: "9F8" },
    condition: ({ state }) => state.bombardment === "afterStorm",
    guard: ({ state }) => state.bombardment === "afterStorm",
    delayMs: 1000,
    suppressMs: 1000,
    postRun: ({ state }) => ({
      state: { ...state, bombardment: "done", bombardmentSide: null },
      alerts: [
        state.bombardmentSide === null
          ? callout("global.dirUnknown")
          : callout("bombardmentSide", { values: { direction: state.bombardmentSide } }),
      ],
    }),
  },
  {
    id: "impression-bombardment",
    eventKind: "ActionEffect",
    match: { abilityId: "AB29", source: remains },
    updateState: ({ state }) => ({ ...state, bombardment: "done", bombardmentSide: null }),
    delayMs: 1000,
    suppressMs: 1000,
    request: () => preservedTerrors,
    postRun: ({ query }) => {
      const side = query?.kind === "positions" ? northTerrorSide(query.positions) : null;
      return {
        alerts: [
          side === null
            ? callout("global.dirUnknown")
            : callout("bombardmentKnockback", {
                values: { direction: side === "W" ? "NW" : "NE" },
              }),
        ],
      };
    },
  },
  {
    id: "memento",
    eventKind: "StartsUsing",
    match: { abilityId: "AB21", source: remains },
    updateState: ({ state }) => ({ ...state, diagonal: null, orthogonal: null }),
  },
  {
    id: "keraunography-resolved",
    eventKind: "ActionEffect",
    match: { abilityId: "B078", source: remains },
    updateState: ({ state }) => ({ ...state, diagonal: null, orthogonal: null }),
  },
  {
    id: "collect-keraunography",
    eventKind: "StartsUsingExtra",
    match: { id: "AB25" },
    updateState: ({ event, state }) => {
      const facing = direction8(headingBearingRadians(event.heading));
      if (facing === "NE" || facing === "SW") {
        return { ...state, diagonal: "NE-SW" };
      }
      if (facing === "NW" || facing === "SE") {
        return { ...state, diagonal: "NW-SE" };
      }
      if (facing === "N" || facing === "S") {
        return { ...state, orthogonal: "vertical" };
      }
      return { ...state, orthogonal: event.y < 0 ? "north" : "south" };
    },
  },
  {
    id: "keraunography",
    eventKind: "StartsUsing",
    match: { abilityId: "AB25", source: remains },
    delayMs: 100,
    suppressMs: 1000,
    postRun: ({ state }) => {
      const next = { ...state, diagonal: null, orthogonal: null };
      if (state.orthogonal === null || state.diagonal === null) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      const southeastSafe = state.diagonal === "NE-SW";
      if (state.orthogonal === "vertical") {
        return { state: next, alerts: [callout(southeastSafe ? "leanRight" : "leanLeft")] };
      }
      const southSafe = state.orthogonal === "north";
      const westSafe = southSafe !== southeastSafe;
      const direction = `${southSafe ? "S" : "N"}${westSafe ? "W" : "E"}`;
      return { state: next, alerts: [callout("direction." + direction)] };
    },
  },
] satisfies EncounterTriggers<State>;
