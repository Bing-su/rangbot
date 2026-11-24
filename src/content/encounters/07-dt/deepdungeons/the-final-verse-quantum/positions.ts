import {
  type EncounterTriggers,
  type Point2,
  bearingRadians,
  callout,
  headingBearingRadians,
} from "$src/content/api";
import {
  center,
  eater,
  exaflareSide,
  grief,
  newExaflarePoint,
  wallDirections,
  wallDodge,
  wallSector,
  wrapWallSector,
} from "$src/content/encounters/07-dt/deepdungeons/final-verse-mechanics";

import type { State } from "./state";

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

function direction(index: number) {
  return wallDirections[index] ?? "Unknown";
}

function blazeSide(
  blaze: Pick<Blaze, "mode" | "frontBack">,
  positions: readonly Point2[],
): LeftRight {
  const side = exaflareSide(positions, blaze.mode);
  if (side === undefined) {
    return "unknown";
  }
  return (side === "west") === (blaze.frontBack === "front") ? "left" : "right";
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
    return callout("wallSingle", { severity: "info", values: { dir: "Unknown", inOut } });
  }
  const single = bearings.length === 2;
  let dodge: ReturnType<typeof wallDodge>;
  for (const wall of single ? [second] : [third, fourth]) {
    if (wall === undefined) {
      continue;
    }
    dodge = wallDodge(first, wall);
    if (dodge !== undefined) {
      break;
    }
  }
  if (dodge === undefined) {
    return single
      ? callout("wallSingle", { severity: "info", values: { dir: "Unknown", inOut } })
      : callout("wallDouble", {
          severity: "info",
          values: { dir1: "Unknown", dir2: "Unknown", inOut },
        });
  }
  const { clockwise, safe } = dodge;
  if (single) {
    return callout("wallSingle", { severity: "info", values: { dir: direction(safe), inOut } });
  }
  const opposite = wrapWallSector(safe + 6);
  const [dir1, dir2] = clockwise
    ? [direction(opposite), direction(safe)]
    : [direction(safe), direction(opposite)];
  return callout("wallDouble", { severity: "info", values: { dir1, dir2, inOut } });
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
      if (blaze === null) {
        return {};
      }
      const needed = blaze.mode === "abyssal" ? 4 : 6;
      const point = newExaflarePoint(blaze.positions, event);
      if (point === undefined || blaze.positions.length >= needed) {
        return {};
      }
      const positions = [...blaze.positions, point];
      const next = { ...state, blaze: { ...blaze, positions } };
      if (positions.length < needed) {
        return { state: next };
      }
      const leftRight = blazeSide(blaze, positions);
      return {
        state: { ...state, blaze: { ...blaze, positions, leftRight } },
        alerts: [
          callout("abyssalPreview", {
            severity: "info",
            values: { frontBack: blaze.frontBack, leftRight },
          }),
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
      const observed = wallSector(bearing);
      if (state.walls.includes(observed)) {
        return {};
      }
      const walls = [...state.walls, observed];
      const next = { ...state, walls };
      if (walls.length < needed) {
        return { state: next };
      }
      const heading = wallSector(headingBearingRadians(event.heading));
      const face = wrapWallSector(heading - observed);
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
