export type Point2 = Readonly<{ x: number; y: number }>;
export const directions8 = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"] as const;
export const cardinals = ["N", "E", "S", "W"] as const;
export const intercardinals = ["NE", "SE", "SW", "NW"] as const;
export const directions16 = [
  "N",
  "NNE",
  "NE",
  "ENE",
  "E",
  "ESE",
  "SE",
  "SSE",
  "S",
  "SSW",
  "SW",
  "WSW",
  "W",
  "WNW",
  "NW",
  "NNW",
] as const;
export type Direction8 = (typeof directions8)[number];
export type Direction16 = (typeof directions16)[number];
export type Side = "left" | "right";
export type RelativeDirection = "front" | "right" | "back" | "left";

// Validated log coordinates can be blank or omitted when the producer has no position.
export function hasCoordinate(coordinate: number | "" | undefined): coordinate is number {
  return coordinate !== "" && coordinate !== undefined;
}

const fullTurn = Math.PI * 2;
const modulo = (value: number, divisor: number) => ((value % divisor) + divisor) % divisor;

export function isCardinal(direction: Direction8): direction is (typeof cardinals)[number] {
  return direction === "N" || direction === "E" || direction === "S" || direction === "W";
}

// Inputs are finite game coordinates; e.g. north of the center has bearing zero.
export function bearingRadians(origin: Point2, point: Point2): number | undefined {
  if (origin.x === point.x && origin.y === point.y) {
    return undefined;
  }
  return modulo(Math.atan2(point.x - origin.x, origin.y - point.y), fullTurn);
}

export function headingBearingRadians(heading: number): number {
  return modulo(Math.PI - heading, fullTurn);
}

function directionIndex(bearing: number, count: number): number {
  const index = (modulo(bearing, fullTurn) * count) / fullTurn + 0.5;
  const nearest = Math.round(index);
  // Preserve clockwise ties after floating point angle conversion and whole turns.
  const snapped = Math.abs(index - nearest) <= Number.EPSILON * count * 4 ? nearest : index;
  return Math.floor(snapped) % count;
}

function directionAt<Direction extends string>(
  directions: readonly Direction[],
  index: number,
): Direction {
  const direction = directions[index];
  if (direction === undefined) {
    throw new RangeError("Direction requires a finite angle or integer rotation");
  }
  return direction;
}

export function direction4(bearing: number): (typeof cardinals)[number] {
  return directionAt(cardinals, directionIndex(bearing, 4));
}

export function direction8(bearing: number): Direction8 {
  return directionAt(directions8, directionIndex(bearing, 8));
}

export function direction16(bearing: number): Direction16 {
  return directionAt(directions16, directionIndex(bearing, 16));
}

// Rotation steps are integers; positive steps turn clockwise, e.g. N + 2 => E.
export function rotate8(direction: Direction8, steps: number): Direction8 {
  return directionAt(directions8, modulo(directions8.indexOf(direction) + steps, 8));
}

export function rotate16(direction: Direction16, steps: number): Direction16 {
  return directionAt(directions16, modulo(directions16.indexOf(direction) + steps, 16));
}

export function distance2d(first: Point2, second: Point2): number {
  return Math.hypot(second.x - first.x, second.y - first.y);
}

export function directionMessageKey(direction: Direction16): `global.dir${Direction16}` {
  return `global.dir${direction}`;
}
