import {
  type Direction8,
  type EncounterTriggers,
  type RuleContext,
  bearingRadians,
  callout,
  intercardinals as corners,
  direction8,
} from "$src/content/api";

import type { Drawing, State, Style } from "./state";

const styles = new Map<string, Style>([
  ["93CA", { red: "marl", blue: "succ", tetherCount: 2 }],
  ["9408", { red: "succ", blue: "marl", tetherCount: 2 }],
  ["A67D", { red: "marl", blue: "marl", tetherCount: 2 }],
  ["A67E", { red: "succ", blue: "succ", tetherCount: 2 }],
  ["A67F", { red: "bomb", blue: "succ", tetherCount: 4 }],
  ["A680", { red: "wing", blue: "succ", tetherCount: 4 }],
  ["A681", { red: "bomb", blue: "marl", tetherCount: 4 }],
  ["A682", { red: "wing", blue: "marl", tetherCount: 4 }],
]);
const [firstStyleId, ...otherStyleIds] = styles.keys();
if (firstStyleId === undefined) {
  throw new Error("Double Style requires at least one cast ID");
}

const opposite = { NE: "SW", SE: "NW", SW: "NE", NW: "SE" } as const;
const mirror = { NE: "NW", NW: "NE", SE: "SW", SW: "SE" } as const;
const sameSide = new Map<Direction8, readonly Direction8[]>([
  ["N", ["NE", "NW"]],
  ["E", ["NE", "SE"]],
  ["S", ["SE", "SW"]],
  ["W", ["SW", "NW"]],
]);
const spam = [
  { x: 100.009, y: 89.999, value: 1 },
  { x: 116.001, y: 116.001, value: 2 },
  { x: 100.009, y: 100.009, value: 3 },
  { x: 110.996, y: 116.001, value: 4 },
];
const quicksand = [
  { x: 116.001, y: 83.987, value: "NE" },
  { x: 116.001, y: 116.001, value: "SE" },
  { x: 83.987, y: 116.001, value: "SW" },
  { x: 83.987, y: 83.987, value: "NW" },
];
function cactus<T>(patterns: readonly { x: number; y: number; value: T }[], x: number, y: number) {
  return patterns.find((point) => Math.abs(x - point.x) < 0.005 && Math.abs(y - point.y) < 0.005)
    ?.value;
}

function isSafeCorner(corner: (typeof corners)[number], actorDir: Direction8, actor: Drawing) {
  if (actor === "bomb") {
    return corner !== actorDir;
  }
  if (actor === "wing") {
    return mirror[corner] !== actorDir;
  }
  const same = sameSide.get(actorDir)?.includes(corner) ?? false;
  return actor === "marl" ? same : !same;
}

function clearDrawing({
  state,
  event,
}: RuleContext<"AddedCombatant" | "RemovedCombatant" | "CombatantMemory", State>) {
  const id = event.id.toUpperCase();
  if (!(id in state.drawingPlacements) && !(id in state.tethers)) {
    return state;
  }
  const { [id]: _placement, ...drawingPlacements } = state.drawingPlacements;
  const { [id]: _tether, ...tethers } = state.tethers;
  return { ...state, drawingPlacements, tethers };
}

export const canvas = [
  {
    id: "drawing-placement",
    eventKind: "ActorSetPos",
    condition: ({ event }) => event.id.startsWith("4"),
    updateState: ({ state, event }) => {
      const bearing = bearingRadians({ x: 100, y: 100 }, event);
      const direction = bearing === undefined ? null : direction8(bearing);
      // Double Style uses the last placement, not the actor's current moving position.
      return {
        ...state,
        drawingPlacements: { ...state.drawingPlacements, [event.id.toUpperCase()]: direction },
      };
    },
  },
  {
    id: "drawing-added",
    eventKind: "AddedCombatant",
    updateState: clearDrawing,
  },
  {
    id: "drawing-removed",
    eventKind: "RemovedCombatant",
    updateState: clearDrawing,
  },
  {
    id: "drawing-memory-lifecycle",
    eventKind: "CombatantMemory",
    condition: ({ event }) => event.change === "Add" || event.change === "Remove",
    updateState: clearDrawing,
  },
  {
    id: "double-style",
    eventKind: "StartsUsing",
    match: { abilityId: [firstStyleId, ...otherStyleIds], source: "Sugar Riot" },
    updateState: ({ event, state }) => ({
      ...state,
      style: styles.get(event.abilityId) ?? null,
      tethers: {},
    }),
  },
  {
    id: "double-style-tethers",
    eventKind: "Tether",
    match: { id: ["013F", "0140"] },
    condition: ({ event, state }) => state.style !== null && event.sourceId.startsWith("4"),
    postRun: ({ event, state }) => {
      if (state.style === null) {
        return {};
      }
      const { red, blue, tetherCount } = state.style;
      const tethers = { ...state.tethers, [event.sourceId.toUpperCase()]: event.id };
      if (Object.keys(tethers).length < tetherCount) {
        return { state: { ...state, tethers } };
      }
      const next = { ...state, style: null, tethers: {} };
      let safe = [...corners];
      for (const [actorId, tether] of Object.entries(tethers)) {
        const dir = state.drawingPlacements[actorId];
        if (dir === undefined || dir === null) {
          return { state: next, diagnostic: "insufficientEvidence" };
        }
        safe = safe.filter((corner) => isSafeCorner(corner, dir, tether === "013F" ? red : blue));
      }
      const [dir] = safe;
      if (safe.length !== 1 || dir === undefined) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      return {
        state: next,
        alerts: [
          callout("launch", { severity: "info", values: { start: opposite[dir], safe: dir } }),
        ],
      };
    },
  },
  {
    id: "cactus-spam",
    eventKind: "StartsUsingExtra",
    match: { id: "A6A1" },
    condition: ({ event }) => cactus(spam, event.x, event.y) !== undefined,
    suppressMs: 9999000,
    postRun: ({ event }) => {
      const pattern = cactus(spam, event.x, event.y);
      if (pattern === undefined) {
        return {};
      }
      return {
        alerts: [
          pattern === 2
            ? callout("cactus2", { severity: "info" })
            : callout("cactus", { severity: "info", values: { pattern } }),
        ],
      };
    },
  },
  {
    id: "cactus-quicksand",
    eventKind: "StartsUsingExtra",
    match: { id: "9A2C" },
    condition: ({ event }) => cactus(quicksand, event.x, event.y) !== undefined,
    suppressMs: 9999000,
    postRun: ({ event }) => {
      const dir = cactus(quicksand, event.x, event.y);
      return dir === undefined
        ? {}
        : { alerts: [callout("quicksand", { severity: "info", values: { dir } })] };
    },
  },
] satisfies EncounterTriggers<State>;
