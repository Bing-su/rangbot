import {
  type Direction16,
  type Point2,
  bearingRadians,
  cardinals,
  direction16,
} from "$src/content/api";

export type Cardinal = (typeof cardinals)[number];
export type HailMoves = 2 | 3 | 4;

export const hailDuration = { 2: 7500, 3: 10500, 4: 13500 } as const;
export const hailMoveAbilities = ["B258", "B259", "B25A"] as const;
const [twoMoves, threeMoves] = hailMoveAbilities;

export function countHailMoves(abilityId: string): HailMoves {
  if (abilityId === twoMoves) {
    return 2;
  }
  return abilityId === threeMoves ? 3 : 4;
}

export function hailCarCenter(
  point: Point2,
  carCenters: readonly number[],
  knownCenter: number | undefined,
): number | undefined {
  // The cars are 30 yalms long, and their centers are 50 yalms apart.
  return carCenters.find((y) => Math.abs(point.y - y) <= 15) ?? knownCenter;
}

export function hailLanding(
  previous: Cardinal,
  moves: HailMoves,
  centerY: number | undefined,
  point: Point2,
): Cardinal | undefined {
  if (moves === 4) {
    return previous;
  }
  const previousIndex = cardinals.indexOf(previous);
  if (moves === 2) {
    return cardinals[(previousIndex + 2) % 4];
  }
  const observed =
    centerY === undefined ? undefined : bearingRadians({ x: 100, y: centerY }, point);
  if (observed === undefined) {
    return undefined;
  }
  const oldBearing = (previousIndex * Math.PI) / 2;
  const delta = ((3 * Math.PI + oldBearing - observed) % (2 * Math.PI)) - Math.PI;
  return cardinals[(previousIndex + (delta > 0 ? 1 : 3)) % 4];
}

export function trainCleaveDirection(
  point: Point2,
  elapsedMs: number,
  motion: {
    angle: number;
    radiansPerMs: number;
  },
): Direction16 | undefined {
  const bearing = bearingRadians({ x: -400, y: -400 }, point);
  return bearing === undefined
    ? undefined
    : direction16(bearing + motion.angle + motion.radiansPerMs * elapsedMs);
}
