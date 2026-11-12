import {
  type Direction8,
  type Point2,
  type Side,
  bearingRadians,
  callout,
  direction8,
  directions8,
  distance2d,
  headingBearingRadians,
  rotate8,
} from "$src/content/api";

export function cleaveSafeDirection(heading: number, side: Side): Direction8 {
  // Clone cleaves are cardinal; round to four facings before rotating to the safe half.
  const bearing = headingBearingRadians(heading);
  const facing = directions8[(Math.round(bearing / (Math.PI / 2)) % 4) * 2];
  if (facing === undefined) {
    throw new Error("Missing cardinal direction");
  }
  return rotate8(facing, side === "left" ? 2 : -2);
}
export function collapseCleaves(directions: readonly Direction8[]): readonly Direction8[] {
  if (directions.length <= 1) {
    return directions;
  }
  for (const [first, second, diagonal] of [
    ["N", "E", "NE"],
    ["S", "E", "SE"],
    ["S", "W", "SW"],
    ["N", "W", "NW"],
  ] as const) {
    if (directions.every((direction) => direction === first || direction === second)) {
      return [diagonal];
    }
  }
  return directions;
}
export function sequenceAlert(
  directions: readonly Direction8[],
  timing: { durationMs: number; expiresAtMs?: never } | { expiresAtMs: number; durationMs?: never },
): ReturnType<typeof callout> {
  return callout(`sequence${directions.length}`, {
    severity: "info",
    ...timing,
    values: Object.fromEntries(
      directions.map((direction, index) => [`dir${index + 1}`, direction]),
    ),
  });
}
export function witchHunt(
  first: Point2,
  second: Point2,
): { direction: Direction8; outToIn: boolean } | undefined {
  const bearing = bearingRadians({ x: 100, y: 100 }, first);
  if (bearing === undefined || distance2d(first, second) === 0) {
    return undefined;
  }
  const outToIn = distance2d(first, second) < 15;
  let clockwise: boolean;
  if (Math.abs(first.x - second.x) < Number.EPSILON) {
    clockwise = first.x < 100 ? first.y < second.y : second.y < first.y;
  } else {
    clockwise = first.y < 100 ? first.x < second.x : second.x < first.x;
  }
  const clockwiseOffset = outToIn ? 6 : 1;
  const counterclockwiseOffset = outToIn ? 2 : 7;
  const offset = clockwise ? clockwiseOffset : counterclockwiseOffset;
  return { direction: rotate8(direction8(bearing), offset), outToIn };
}
