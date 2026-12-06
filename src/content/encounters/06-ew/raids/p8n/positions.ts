import {
  type Direction8,
  type Point2,
  bearingRadians,
  callout,
  direction8,
  directions8,
  isCardinal,
  rotate8,
} from "$src/content/api";

const center = { x: 100, y: 100 };
const eastWest = ["outsideWest", "insideWest", "insideEast", "outsideEast"] as const;
const northSouth = ["outsideNorth", "insideNorth", "insideSouth", "outsideSouth"] as const;
const lanes = [
  "outsideNorth",
  "insideNorth",
  "outsideEast",
  "insideEast",
  "outsideSouth",
  "insideSouth",
  "outsideWest",
  "insideWest",
] as const;

function ventDirection(point: Point2): Direction8 | undefined {
  const bearing = bearingRadians(center, point);
  return bearing === undefined ? undefined : direction8(bearing);
}

export function ventCallout(positions: readonly Point2[]): ReturnType<typeof callout> | undefined {
  const [first, second] = positions;
  if (positions.length !== 2 || first === undefined || second === undefined) {
    return undefined;
  }
  const a = ventDirection(first);
  const b = ventDirection(second);
  if (a === undefined || b === undefined || isCardinal(a) || isCardinal(b)) {
    return undefined;
  }
  const firstIndex = directions8.indexOf(a);
  const secondIndex = directions8.indexOf(b);
  const low = Math.min(firstIndex, secondIndex);
  const high = Math.max(firstIndex, secondIndex);
  const difference = high - low;

  // Adjacent vents share one wall. The opposite wall is safe, including north across the wrap.
  if (difference === 2 || difference === 6) {
    const safe = difference === 6 ? "S" : directions8[((low + high) / 2 + 4) % 8];
    return safe === undefined ? undefined : callout(`direction.${safe}`);
  }
  if (difference === 4) {
    const firstSafe = rotate8(firstIndex < secondIndex ? a : b, -2);
    const secondSafe = rotate8(firstIndex < secondIndex ? b : a, -2);
    return callout("ventPair", { values: { first: firstSafe, second: secondSafe } });
  }
  return undefined;
}

export function torchCallout(positions: readonly Point2[]): ReturnType<typeof callout> | undefined {
  if (positions.length === 0) {
    return undefined;
  }
  const safe = new Set(lanes);
  for (const { x, y } of positions) {
    const column = eastWest[Math.floor((x - 85) / 10)];
    const row = northSouth[Math.floor((y - 85) / 10)];
    if (column === undefined || row === undefined) {
      return undefined;
    }
    safe.delete(column);
    safe.delete(row);
  }
  const [first, second] = safe;
  if (first === undefined || safe.size > 2) {
    return undefined;
  }
  if (second === undefined) {
    return callout(`lane.${first}`);
  }
  return callout("torchPair", { values: { first, second } });
}
