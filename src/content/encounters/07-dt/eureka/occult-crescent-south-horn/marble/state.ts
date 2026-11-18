import type { Direction8, Point2 } from "$src/content/api";

export const marbleDragon = "Marble Dragon";
export const marbleCenter = { x: -337, y: 157 };
export type Clock = "clockwise" | "counterclockwise";
export type Axis = "northSouth" | "eastWest";
export type MarbleState = {
  rain: number | null;
  blizzards: number;
  side: "E" | "W" | null;
  crossAxis: Axis | null;
  clock: Clock | null;
  crossSpawns: Record<string, Point2 & { atMs: number }>;
  queriedCrosses: readonly Point2[];
  dive: { startedAt: number; direction: Direction8 | null } | null;
  wickedWater: boolean;
  tankbusterActive: boolean;
  delugeTargets: readonly string[];
};

export function initialMarble(): MarbleState {
  return {
    rain: null,
    blizzards: 0,
    side: null,
    crossAxis: null,
    clock: null,
    crossSpawns: {},
    queriedCrosses: [],
    dive: null,
    wickedWater: false,
    tankbusterActive: false,
    delugeTargets: [],
  };
}
