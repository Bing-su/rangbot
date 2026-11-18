import {
  type Direction8,
  type EncounterTriggers,
  bearingRadians,
  callout,
  headingBearingRadians,
  intercardinals,
  responses,
} from "$src/content/api";

import type { State } from "./encounter";

export type ColdFeatState = {
  fluffleCount: number | null;
  cleaves: Record<string, Direction8 | null>;
  tethers: string[];
  followup: Direction8[];
};

const boss = "Ryoqor Terteh";
const center = { x: -108, y: 119 };
type Route = { first: Direction8[]; second: Direction8[] };
const unknown: Route = { first: [], second: [] };

function iceScream(x: number, y: number, heading: number): Direction8 | null {
  const position = bearingRadians(center, { x, y });
  if (position === undefined) {
    return null;
  }
  const origin = Math.round(position / (Math.PI / 2)) % 4;
  const facing = Math.round(headingBearingRadians(heading) / (Math.PI / 2)) % 4;
  const sum = origin + facing;
  if (sum === 1) {
    return "NE";
  }
  if (sum === 5) {
    return "SW";
  }
  if (sum === 3) {
    return origin === 1 || origin === 2 ? "SE" : "NW";
  }
  return null;
}

function frozenSwirl(x: number, y: number): Direction8 | null {
  if (x === center.x || y === center.y) {
    return null;
  }
  return `${y < center.y ? "N" : "S"}${x < center.x ? "W" : "E"}`;
}

function openingRoute(round: number, tethered: Direction8[]): Route {
  if (tethered.length !== 2) {
    return unknown;
  }
  if (round === 1) {
    return {
      first: tethered,
      second: intercardinals.filter((direction) => !tethered.includes(direction)),
    };
  }
  if (tethered.every((direction) => direction.startsWith("N"))) {
    return { first: ["N"], second: ["S"] };
  }
  if (tethered.every((direction) => direction.startsWith("S"))) {
    return { first: ["S"], second: ["N"] };
  }
  return unknown;
}

function safeDirections(
  state: Readonly<{
    fluffleCount: number | null;
    cleaves: Readonly<Record<string, Direction8 | null>>;
    tethers: readonly string[];
  }>,
): Route {
  const { fluffleCount } = state;
  const delayed = state.tethers.map((actor) => state.cleaves[actor]);
  if (
    fluffleCount === null ||
    fluffleCount === 0 ||
    state.tethers.length < 2 ||
    delayed.some((direction) => direction === null || direction === undefined)
  ) {
    return unknown;
  }
  if (fluffleCount < 3) {
    return openingRoute(
      fluffleCount,
      intercardinals.filter((direction) => delayed.includes(direction)),
    );
  }
  const tetheredIds = new Set(state.tethers);
  const immediate = new Set(
    Object.entries(state.cleaves)
      .filter(([actor]) => !tetheredIds.has(actor))
      .map(([, direction]) => direction),
  );
  const first = intercardinals.filter((direction) => !immediate.has(direction));
  if (immediate.has(null) || first.length !== 1) {
    return unknown;
  }
  const second = intercardinals.filter((direction) => !delayed.includes(direction));
  return { first, second: second.length === 1 ? second : [] };
}

function coldFeatCall(stage: "start" | "move", directions: readonly Direction8[]) {
  const [first, second] = directions;
  const severity = stage === "start" ? "alert" : "info";
  const durationMs = stage === "start" ? 9500 : 3000;
  if (first === undefined) {
    return callout(stage === "start" ? "avoidUntethered" : "avoidRemaining", {
      severity,
      durationMs,
    });
  }
  if (second === undefined) {
    return callout(stage === "start" ? "startDirection" : "moveDirection", {
      severity,
      durationMs,
      values: { first },
    });
  }
  return callout(stage === "start" ? "startEither" : "moveEither", {
    severity,
    durationMs,
    values: { first, second },
  });
}

export const coldFeatTriggers = [
  {
    id: "frosting-fracas",
    eventKind: "StartsUsing",
    match: { abilityId: "8DB8", source: boss },
    response: responses.aoe(),
  },
  {
    id: "fluffle-up",
    eventKind: "StartsUsing",
    match: { abilityId: "8DA9", source: boss },
    updateState: ({ state }) => ({
      ...state,
      fluffleCount: state.fluffleCount === null ? null : state.fluffleCount + 1,
      cleaves: {},
      tethers: [],
      followup: [],
    }),
  },
  {
    id: "ice-scream",
    eventKind: "StartsUsing",
    match: { abilityId: "8DAE", source: "Rorrloh Teh" },
    updateState: ({ event, state }) => {
      const { x, y, heading } = event;
      const direction =
        typeof x === "number" && typeof y === "number" && typeof heading === "number"
          ? iceScream(x, y, heading)
          : null;
      return { ...state, cleaves: { ...state.cleaves, [event.sourceId]: direction } };
    },
  },
  {
    id: "frozen-swirl",
    eventKind: "StartsUsing",
    match: { abilityId: "8DAF", source: "Qorrloh Teh" },
    updateState: ({ event, state }) => {
      const { x, y } = event;
      const direction = typeof x === "number" && typeof y === "number" ? frozenSwirl(x, y) : null;
      return { ...state, cleaves: { ...state.cleaves, [event.sourceId]: direction } };
    },
  },
  {
    id: "cold-feat-tether",
    eventKind: "Tether",
    match: { id: "0110", target: boss },
    condition: ({ event, state }) => !state.tethers.includes(event.sourceId),
    updateState: ({ event, state }) => ({ ...state, tethers: [...state.tethers, event.sourceId] }),
  },
  {
    id: "cold-feat",
    eventKind: "StartsUsing",
    match: { abilityId: "8DAA", source: boss },
    postRun: ({ state }) => {
      const { first, second } = safeDirections(state);
      return { state: { ...state, followup: second }, alerts: [coldFeatCall("start", first)] };
    },
  },
  {
    id: "cold-feat-followup",
    eventKind: "StartsUsing",
    match: { abilityId: "8DAA", source: boss },
    delayMs: 9500,
    task: { cancelOn: { triggerId: "fluffle-up" } },
    postRun: ({ state }) => ({
      state: { ...state, cleaves: {}, tethers: [], followup: [] },
      alerts: [coldFeatCall("move", state.followup)],
    }),
  },
  {
    id: "sparkling-sprinkling",
    eventKind: "StartsUsing",
    match: { abilityId: "8F69", source: boss },
    alert: callout("avoidLinesThenSpread", { severity: "info", durationMs: 8000 }),
  },
] satisfies EncounterTriggers<State>;
