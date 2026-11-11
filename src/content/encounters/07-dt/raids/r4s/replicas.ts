import {
  type Direction8,
  type Point2,
  bearingRadians,
  direction8,
  rotate8,
} from "$src/content/api";

import type { Cleave } from "./state";

export const intercards = ["NE", "SE", "SW", "NW"] as const;
export function replicaDirection(point: Point2): Direction8 | undefined {
  const bearing = bearingRadians({ x: 100, y: 165 }, point);
  return bearing === undefined ? undefined : direction8(bearing);
}
export function isCardinal(dir: Direction8): boolean {
  return dir === "N" || dir === "E" || dir === "S" || dir === "W";
}

export function twilightSafe(
  cleaves: readonly (Cleave & { direction: Direction8 })[],
  first: boolean,
): Direction8 | undefined {
  const wave = cleaves.filter((cleave) => cleave.first === first);
  if (wave.length !== 2 || wave.some(({ direction }) => !isCardinal(direction))) {
    return undefined;
  }
  const safe = intercards.filter((candidate) =>
    wave.every(({ direction, side }) => {
      // Replicas face inward; their left cleave covers the clockwise half of the arena.
      const offsets = side === "left" ? [1, 3] : [-1, -3];
      return offsets.every((offset) => rotate8(direction, offset) !== candidate);
    }),
  );
  return safe.length === 1 ? safe[0] : undefined;
}
