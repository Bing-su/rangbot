import {
  type ActorReference,
  type EncounterTrigger,
  type EncounterTriggers,
  type Point2,
  actionExecutionKey,
  callout,
  positionEvidence,
} from "$src/content/api";

import { type State, source } from "./state";

const crossFlag = "00020001";
const diagonalFlag = "00400020";

const rows = [
  [
    ["01", "cornerNW"],
    ["02", "outsideNNW"],
    ["03", "outsideNNE"],
    ["04", "cornerNE"],
  ],
  [
    ["0F", "outsideWNW"],
    ["05", "insideNW"],
    ["06", "insideNE"],
    ["10", "outsideENE"],
  ],
  [
    ["0D", "outsideWSW"],
    ["07", "insideSW"],
    ["08", "insideSE"],
    ["0E", "outsideESE"],
  ],
  [
    ["09", "cornerSW"],
    ["0A", "outsideSSW"],
    ["0B", "outsideSSE"],
    ["0C", "cornerSE"],
  ],
] as const;

const tiles = rows.flatMap((row, y) =>
  row.map(([location, label], x) => ({ location, label, x, y })),
);
const order = [
  "insideNW",
  "insideNE",
  "insideSW",
  "insideSE",
  "cornerNW",
  "cornerNE",
  "cornerSW",
  "cornerSE",
  "outsideNNW",
  "outsideNNE",
  "outsideSSW",
  "outsideSSE",
  "outsideWNW",
  "outsideENE",
  "outsideWSW",
  "outsideESE",
] as const;

const pairedTile = new Map([
  ["insideNW", "outsideSSW"],
  ["insideNE", "outsideSSE"],
  ["insideSW", "outsideNNW"],
  ["insideSE", "outsideNNE"],
  ["cornerNW", "outsideWSW"],
  ["cornerNE", "outsideESE"],
  ["cornerSE", "outsideENE"],
  ["cornerSW", "outsideWNW"],
]);
const frontBackTiles = new Set(["outsideNNW", "outsideNNE", "outsideSSW", "outsideSSE"]);
const sideTiles = new Set(["outsideWNW", "outsideENE", "outsideWSW", "outsideESE"]);
const westTiles = new Set(["insideNW", "insideSW", "cornerNW", "cornerSW"]);
const eastTiles = new Set(["insideNE", "insideSE", "cornerNE", "cornerSE"]);
const safeCounts = new Map([
  [1, 4],
  [2, 1],
  [3, 2],
  [5, 2],
  [6, 4],
  [7, 1],
  [8, 4],
]);
const queryTiming = { maxAgeMs: 500, timeoutMs: 500 };

function positionLocation(position: Point2) {
  const x = Math.floor((position.x - 83) / 10);
  const y = Math.floor((position.y - 83) / 10);
  return tiles.find((tile) => tile.x === x && tile.y === y)?.location;
}

function safeTiles(state: Readonly<State>, tethered: ReadonlySet<string>) {
  const blocked = new Set<string>();
  for (const [location, pattern] of Object.entries(state.tiles)) {
    const anchor = tiles.find((tile) => tile.location === location);
    if (anchor === undefined) {
      return [];
    }
    const isCross = (pattern === "cross") !== tethered.has(location);
    for (const tile of tiles) {
      const dx = Math.abs(anchor.x - tile.x);
      const dy = Math.abs(anchor.y - tile.y);
      if (isCross ? dx === 0 || dy === 0 : dx === dy) {
        blocked.add(tile.label);
      }
    }
  }
  return order.filter((tile) => !blocked.has(tile));
}

function resolveCachexia(state: Readonly<State>, front: readonly string[]) {
  const side = state.predationSide;
  if (side === null) {
    return {};
  }
  const allowed = side === "left" ? westTiles : eastTiles;
  const anchor = front.find((tile) => allowed.has(tile));
  const pair = anchor === undefined ? undefined : pairedTile.get(anchor);
  const next = { ...state, cachexiaSafeSide: side };
  if (anchor === undefined || pair === undefined) {
    return { state: next };
  }
  return {
    state: next,
    alerts: [
      callout("polySix", {
        severity: "info",
        durationMs: 10000,
        values: { side, dir1: anchor, dir2: pair },
      }),
    ],
  };
}

function resolvePoly(state: Readonly<State>, safe: readonly string[]) {
  const [first, second] = safe;
  if (first === undefined || safe.length !== safeCounts.get(state.poly)) {
    return {};
  }
  const options = { severity: "info" as const, durationMs: 10000 };
  switch (state.poly) {
    case 1:
    case 8:
      if (first === "insideNW" || first === "insideNE") {
        const west = first === "insideNW";
        return {
          alerts: [
            callout("polyPair", {
              ...options,
              values: {
                dir1: west ? "insideWest" : "insideEast",
                dir2: west ? "outsideEast" : "outsideWest",
              },
            }),
          ],
        };
      }
      return {};
    case 2:
    case 7:
      return safe.length === 1
        ? { alerts: [callout("polySingle", { ...options, values: { dir1: first } })] }
        : {};
    case 3:
      return second !== undefined
        ? { alerts: [callout("polyPair", { ...options, values: { dir1: first, dir2: second } })] }
        : {};
    case 5:
      return second !== undefined && frontBackTiles.has(first) && sideTiles.has(second)
        ? { state: { ...state, frontBackTile: first, sideTile: second } }
        : {};
    case 6:
      return second !== undefined ? resolveCachexia(state, [first, second]) : {};
    default:
      return {};
  }
}

const polyominoid = {
  id: "polyominoid",
  eventKind: "ActionExecution",
  match: { abilityId: ["7866", "7868"], source },
  updateState: ({ state, event }) => ({ ...state, polyAction: actionExecutionKey(event) }),
  capture: ({ event }) => ({ key: actionExecutionKey(event) }),
  guard: ({ capture, state }) => state.polyAction === capture.key,
  delayMs: 2000,
  request: ({ state, nowMs }) =>
    state.tileActors.length === 0
      ? undefined
      : {
          actorIds: state.tileActors.map(({ id }) => id),
          notBeforeMs: nowMs,
          ...queryTiming,
        },
  postRun: ({ state, world, query }) => {
    const next = {
      ...state,
      poly: state.poly + 1,
      tiles: {},
      tileActors: [],
      frontBackTile: null,
      sideTile: null,
      cachexiaSafeSide: null,
    };
    if (next.poly === 4) {
      return { state: next };
    }
    if (Object.keys(state.tiles).length < 2) {
      return { state: next, diagnostic: "insufficientEvidence" };
    }
    const tethered = new Set<string>();
    for (const actor of state.tileActors) {
      const position = positionEvidence(world, actor, queryTiming, query);
      const location = position === undefined ? undefined : positionLocation(position);
      if (location === undefined) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      tethered.add(location);
    }
    return { state: next, ...resolvePoly(next, safeTiles(state, tethered)) };
  },
} satisfies EncounterTrigger<State, { key: string }>;

export const tileTriggers = [
  {
    id: "polyominoid-tethers",
    eventKind: "Tether",
    match: { id: "00CF" },
    updateState: ({ state, event, world }) => {
      const refs = new Map(state.tileActors.map((actor) => [actor.id, actor]));
      for (const id of [event.sourceId, event.targetId]) {
        const actor: ActorReference | null = world.actor(id).reference;
        if (actor !== null) {
          refs.set(actor.id, actor);
        }
      }
      return { ...state, tileActors: [...refs.values()] };
    },
  },
  {
    id: "polyominoid-map",
    eventKind: "MapEffect",
    match: { flags: [crossFlag, diagonalFlag] },
    condition: ({ event }) => event.location !== "00",
    updateState: ({ state, event }) => ({
      ...state,
      tiles: { ...state.tiles, [event.location]: event.flags === crossFlag ? "cross" : "diagonal" },
    }),
  },
  polyominoid,
] satisfies EncounterTriggers<State>;
