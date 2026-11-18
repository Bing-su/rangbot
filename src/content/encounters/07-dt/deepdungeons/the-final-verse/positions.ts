import { type EncounterTriggers, type Point2, bearingRadians, callout } from "$src/content/api";

import type { State } from "./encounter";

const grief = "Eminent Grief";
const eater = "Devoured Eater";
const center = { x: -600, y: -300 };
const info = { severity: "info" } as const;
const wallDirections = [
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
type LeftRight = "left" | "right";

export type PositionState = {
  abyssalFrontBack: FrontBack | null;
  abyssalLeftRight: LeftRight | null;
  collectingExaflares: boolean;
  exaflares: Point2[];
  firstWall: number | null;
  wallResolved: boolean;
};

function abyssalPreview(frontBack: FrontBack | null, leftRight: LeftRight | null) {
  if (frontBack === null || leftRight === null) {
    return [];
  }
  return [callout("abyssalPreview", { ...info, values: { frontBack, leftRight } })];
}

export const positionTriggers = [
  {
    id: "abyssal-blaze-front-back",
    eventKind: "ActionEffect",
    match: { abilityId: ["AC2A", "AC2C"], source: grief },
    postRun: ({ event, state }) => {
      const frontBack = event.abilityId === "AC2A" ? "front" : "back";
      return {
        state: { ...state, abyssalFrontBack: frontBack, collectingExaflares: false },
        alerts: abyssalPreview(frontBack, state.abyssalLeftRight),
      };
    },
  },
  {
    id: "abyssal-blaze-left-right",
    eventKind: "ActionEffect",
    match: { abilityId: ["AC2B", "AC2D"], source: grief },
    updateState: ({ state }) => ({
      ...state,
      collectingExaflares: true,
      abyssalLeftRight: null,
      exaflares: [],
    }),
  },
  {
    id: "abyssal-blaze-exaflare-positions",
    eventKind: "AbilityExtra",
    match: { id: "AC2E" },
    condition: ({ state }) => state.collectingExaflares && state.exaflares.length < 4,
    postRun: ({ event, state }) => {
      const { x, y } = event;
      if (
        typeof x !== "number" ||
        typeof y !== "number" ||
        x === 0 ||
        y === 0 ||
        state.exaflares.some((point) => point.x === x && point.y === y)
      ) {
        return {};
      }
      const exaflares = [...state.exaflares, { x, y }];
      const next = { ...state, exaflares };
      if (exaflares.length < 4) {
        return { state: next };
      }
      const reachesWest = exaflares.some((point) => point.x < -615);
      const reachesEast = exaflares.some((point) => point.x > -585);
      if (reachesWest === reachesEast) {
        return { state: { ...next, abyssalLeftRight: null }, diagnostic: "insufficientEvidence" };
      }
      const leftRight = reachesWest ? "right" : "left";
      return {
        state: { ...next, abyssalLeftRight: leftRight },
        alerts: abyssalPreview(state.abyssalFrontBack, leftRight),
      };
    },
  },
  {
    id: "abyssal-blaze",
    eventKind: "StartsUsing",
    match: { abilityId: "AC2F", source: grief },
    suppressMs: 1000,
    postRun: ({ state }) => ({
      state: {
        ...state,
        abyssalFrontBack: null,
        abyssalLeftRight: null,
        collectingExaflares: false,
        exaflares: [],
      },
      alerts: [
        callout("abyssalDodge", {
          durationMs: 16000,
          values: {
            frontBack: state.abyssalFrontBack ?? "unknown",
            leftRight: state.abyssalLeftRight ?? "unknown",
          },
        }),
      ],
    }),
  },
  {
    id: "bounds-of-sin-walls",
    eventKind: "StartsUsingExtra",
    match: { id: "AC33" },
    condition: ({ state }) => !state.wallResolved,
    postRun: ({ event, state }) => {
      if (event.x === 0 && event.y === 0) {
        return {};
      }
      const bearing = bearingRadians(center, event);
      if (bearing === undefined) {
        return {};
      }
      const current = Math.round((bearing * 6) / Math.PI) % 12;
      const first = state.firstWall;
      if (first === null) {
        return { state: { ...state, firstWall: current } };
      }
      if (first === current) {
        return {};
      }
      const rotation = (current + 12 - first) % 12;
      const dodge = rotation === 1 ? (first + 11) % 12 : (first + 1) % 12;
      const direction = rotation === 1 || rotation === 11 ? wallDirections[dodge] : undefined;
      return {
        state: { ...state, wallResolved: true },
        alerts: [callout("dodgeWalls", { ...info, values: { direction: direction ?? "Unknown" } })],
      };
    },
  },
  {
    id: "bounds-of-sin-walls-cleanup",
    eventKind: "ActionEffect",
    match: { abilityId: "AC34", source: eater },
    updateState: ({ state }) => ({ ...state, firstWall: null, wallResolved: false }),
  },
] satisfies EncounterTriggers<State>;
