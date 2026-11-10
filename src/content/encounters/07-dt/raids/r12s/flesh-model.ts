import { type Direction8, type Point2, bearingRadians, rotate8 } from "$src/content/api";

export type InLineOrder = 1 | 2 | 3 | 4;
export type FleshState = {
  orders: Readonly<Record<string, InLineOrder>>;
  bond: "alpha" | "beta" | null;
  towers: readonly Direction8[];
  coilStart: Direction8 | null;
  splits: number;
  chainLinks: readonly string[];
};

const inLineEffects = new Map<string, InLineOrder>([
  ["BBC", 1],
  ["BBD", 2],
  ["BBE", 3],
  ["D7B", 4],
]);

// Return the assignment itself so callers need no separate membership or prototype check.
export function inLineOrder(effectId: string): InLineOrder | undefined {
  return inLineEffects.get(effectId);
}
export const towerIndex: Readonly<Record<InLineOrder, number>> = { 1: 2, 2: 3, 3: 0, 4: 1 };
const towerPatterns: Readonly<Partial<Record<Direction8, readonly Direction8[]>>> = {
  SE: ["SE", "NW", "SW", "NE"],
  NE: ["NE", "SW", "NW", "SE"],
  NW: ["NW", "SE", "NE", "SW"],
  SW: ["SW", "NE", "SE", "NW"],
};
const quadrants: readonly Direction8[] = ["NE", "SE", "SW", "NW"];

export function initialFlesh(): FleshState {
  return { orders: {}, bond: null, towers: [], coilStart: null, splits: 0, chainLinks: [] };
}

// Four fixed quadrant plans belong to Phagocyte Spotlight, not to compass arithmetic.
export function blobTowerPattern(point: Point2): readonly Direction8[] | undefined {
  const bearing = bearingRadians({ x: 100, y: 100 }, point);
  const quadrant =
    bearing === undefined ? undefined : quadrants[Math.floor(bearing / (Math.PI / 2))];
  return quadrant === undefined ? undefined : towerPatterns[quadrant];
}

export function coilExit(state: FleshState, opposite = false): Direction8 | undefined {
  if (state.coilStart === null) {
    return undefined;
  }
  return rotate8(state.coilStart, -2 * state.splits + (opposite ? 4 : 0));
}

export function addChainLink(state: FleshState, sourceId: string, targetId: string): FleshState {
  const identity = sourceId < targetId ? `${sourceId}:${targetId}` : `${targetId}:${sourceId}`;
  return state.chainLinks.includes(identity)
    ? state
    : { ...state, chainLinks: [...state.chainLinks, identity] };
}
