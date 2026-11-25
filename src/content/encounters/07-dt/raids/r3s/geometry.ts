import {
  type Direction8,
  bearingRadians,
  direction8,
  directions8,
  rotate8,
} from "$src/content/api";
import { hasCoordinate } from "$src/content/geometry";

export type Clone = { id: string; cleave: Direction8 };

export function actorDirection(
  x: number | "" | undefined,
  y: number | "" | undefined,
): Direction8 | undefined {
  if (!hasCoordinate(x) || !hasCoordinate(y)) {
    return undefined;
  }
  const bearing = bearingRadians({ x: 100, y: 100 }, { x, y });
  return bearing === undefined ? undefined : direction8(bearing);
}

function cleaves(cleave: Direction8, spot: Direction8) {
  return [-2, -1, 0, 1, 2].some((offset) => rotate8(cleave, offset) === spot);
}

export function cloneSafeSpots(
  mine: Clone,
  other: Clone,
  mist?: Direction8,
): { first: Direction8[]; last: Direction8 } | undefined {
  // Our tethered clone's first cleave is safe for us; its return cleave is not.
  const first = directions8.filter(
    (spot) =>
      cleaves(mine.cleave, spot) &&
      !cleaves(other.cleave, spot) &&
      (mist === undefined || spot !== rotate8(mist, 4)),
  );
  const lastBeforeReturn = directions8.find(
    (spot) => !cleaves(mine.cleave, spot) && !cleaves(other.cleave, spot),
  );
  if (first.length === 0 || lastBeforeReturn === undefined) {
    return undefined;
  }
  return { first, last: rotate8(lastBeforeReturn, 4) };
}

export function towerSafeSpots(
  boss: Direction8,
  abilityId: string,
):
  | { firstDir1: Direction8; firstDir2: Direction8; secondDir: Direction8; move: boolean }
  | undefined {
  const firstRight = abilityId === "9AE8" || abilityId === "9AE9";
  const secondRight = abilityId === "9AE8" || abilityId === "9AEB";
  const firstSafe = rotate8(boss, firstRight ? 2 : 6);
  const first = directions8.filter(
    (spot, index) =>
      index % 2 === 1 && (spot === rotate8(firstSafe, -1) || spot === rotate8(firstSafe, 1)),
  );
  const [firstDir1, firstDir2] = first;
  if (firstDir1 === undefined || firstDir2 === undefined) {
    return undefined;
  }
  return {
    firstDir1,
    firstDir2,
    secondDir: rotate8(boss, secondRight ? 6 : 2),
    move: firstRight === secondRight,
  };
}
