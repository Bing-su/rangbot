import {
  type EncounterTriggers,
  type Point2,
  bearingRadians,
  callout,
  headingBearingRadians,
} from "$src/content/api";

import { type State, eater, grief, info } from "./state";

const center = { x: -600, y: -300 };
const directions = [
  "N",
  "NNE",
  "ENE",
  "E",
  "ESE",
  "SSE",
  "S",
  "SSW",
  "WSW",
  "W",
  "WNW",
  "NNW",
] as const;

type FrontBack = "front" | "back";
type LeftRight = "left" | "right" | "unknown";
type Blaze = {
  frontBack: FrontBack;
  mode: "abyssal" | "scourging";
  positions: Point2[];
  leftRight: LeftRight;
};

export type PositionState = {
  blaze: Blaze | null;
  boundsCasts: number;
  walls: number[];
};

function sector(bearing: number) {
  return Math.round((bearing * 6) / Math.PI) % 12;
}

function wrap(index: number) {
  return (index + 12) % 12;
}

function direction(index: number) {
  return directions[index] ?? "Unknown";
}

function blazeSide(
  blaze: Pick<Blaze, "mode" | "frontBack">,
  positions: readonly Point2[],
): LeftRight {
  const abyssal = blaze.mode === "abyssal";
  const westEdge = abyssal ? -615 : -603;
  const eastEdge = abyssal ? -585 : -597;
  const needed = abyssal ? 1 : 3;
  let west = 0;
  let east = 0;
  for (const { x } of positions) {
    west += Number(x < westEdge);
    east += Number(x > eastEdge);
  }
  const reachesWest = west >= needed;
  const reachesEast = east >= needed;
  if (reachesWest === reachesEast) {
    return "unknown";
  }
  return reachesWest === (blaze.frontBack === "front") ? "left" : "right";
}

function wallsNeeded(cast: number) {
  if (cast === 1 || cast === 3) {
    return 4;
  }
  return cast >= 2 && cast <= 5 ? 2 : 0;
}

function wallAdvice(bearings: readonly number[], inOut: string) {
  const [first, second, third, fourth] = bearings;
  if (first === undefined) {
    return callout("wallSingle", { ...info, values: { dir: "Unknown", inOut } });
  }
  const single = bearings.length === 2;
  const adjacent = (wall: number | undefined) =>
    wall !== undefined && (wrap(wall - first) === 1 || wrap(wall - first) === 11);
  const next = single ? second : [third, fourth].find(adjacent);
  if (next === undefined || !adjacent(next)) {
    return single
      ? callout("wallSingle", { ...info, values: { dir: "Unknown", inOut } })
      : callout("wallDouble", { ...info, values: { dir1: "Unknown", dir2: "Unknown", inOut } });
  }
  const clockwise = wrap(next - first) === 1;
  const safe = wrap(first + (clockwise ? -1 : 1));
  if (single) {
    return callout("wallSingle", { ...info, values: { dir: direction(safe), inOut } });
  }
  const opposite = wrap(safe + 6);
  const [dir1, dir2] = clockwise
    ? [direction(opposite), direction(safe)]
    : [direction(safe), direction(opposite)];
  return callout("wallDouble", { ...info, values: { dir1, dir2, inOut } });
}

export const positionTriggers = [
  {
    id: "blaze-pattern",
    eventKind: "StartsUsing",
    match: { abilityId: ["AC4F", "AC50", "AEFD", "AEFE"], source: grief },
    updateState: ({ event, state }) => ({
      ...state,
      blaze: {
        mode: event.abilityId === "AC4F" || event.abilityId === "AC50" ? "abyssal" : "scourging",
        frontBack: event.abilityId === "AC4F" || event.abilityId === "AEFD" ? "front" : "back",
        positions: [],
        leftRight: "unknown",
      },
    }),
  },
  {
    id: "blaze-positions",
    eventKind: "AbilityExtra",
    match: { id: "AC53" },
    postRun: ({ event, state }) => {
      const { blaze } = state;
      const { x, y } = event;
      if (blaze === null || x === "" || y === "" || x === 0 || y === 0) {
        return {};
      }
      const needed = blaze.mode === "abyssal" ? 4 : 6;
      if (
        blaze.positions.length >= needed ||
        blaze.positions.some((point) => point.x === x && point.y === y)
      ) {
        return {};
      }
      const positions = [...blaze.positions, { x, y }];
      const next = { ...state, blaze: { ...blaze, positions } };
      if (positions.length < needed) {
        return { state: next };
      }
      const leftRight = blazeSide(blaze, positions);
      return {
        state: { ...state, blaze: { ...blaze, positions, leftRight } },
        alerts: [
          callout("abyssalPreview", { ...info, values: { frontBack: blaze.frontBack, leftRight } }),
        ],
      };
    },
  },
  {
    id: "blaze-dodge",
    eventKind: "StartsUsing",
    match: { abilityId: ["AC54", "AC56"], source: grief },
    suppressMs: 1000,
    postRun: ({ state }) => ({
      state: { ...state, blaze: null },
      alerts: [
        callout("abyssalDodge", {
          durationMs: 14000,
          values: {
            frontBack: state.blaze?.frontBack ?? "unknown",
            leftRight: state.blaze?.leftRight ?? "unknown",
          },
        }),
      ],
    }),
  },
  {
    id: "bounds-start",
    eventKind: "StartsUsing",
    match: { abilityId: "AC59", source: eater },
    updateState: ({ state }) => ({ ...state, boundsCasts: state.boundsCasts + 1, walls: [] }),
  },
  {
    id: "bounds-checkpoint-shackles",
    eventKind: "ActionEffect",
    match: { abilityId: ["AC72", "AF01"], source: eater },
    updateState: ({ state }) => ({ ...state, boundsCasts: 1 }),
  },
  {
    id: "bounds-checkpoint-crime-and-punishment",
    eventKind: "ActionEffect",
    match: { abilityId: "AC86", source: eater },
    updateState: ({ state }) => ({ ...state, boundsCasts: 2 }),
  },
  {
    id: "bounds-walls",
    eventKind: "StartsUsingExtra",
    match: { id: "AC5A" },
    postRun: ({ event, state }) => {
      const needed = wallsNeeded(state.boundsCasts);
      if (state.walls.length >= needed || (event.x === 0 && event.y === 0)) {
        return {};
      }
      const bearing = bearingRadians(center, event);
      if (bearing === undefined) {
        return {};
      }
      const observed = sector(bearing);
      if (state.walls.includes(observed)) {
        return {};
      }
      const walls = [...state.walls, observed];
      const next = { ...state, walls };
      if (walls.length < needed) {
        return { state: next };
      }
      const heading = sector(headingBearingRadians(event.heading));
      const face = wrap(heading - observed);
      const inOut = face === 0 ? "in" : "unknown";
      const dodge = face === 6 ? "out" : inOut;
      return { state: next, alerts: [wallAdvice(walls, dodge)] };
    },
  },
  {
    id: "bounds-cleanup",
    eventKind: "ActionEffect",
    match: { abilityId: ["AC5B", "AC5C"], source: eater },
    updateState: ({ state }) => ({ ...state, walls: [] }),
  },
] satisfies EncounterTriggers<State>;
