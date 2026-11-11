import { directions8, rotate8 } from "$src/content/api";
import { expect, it, vi } from "vite-plus/test";

import { actorDirection, cloneSafeSpots, towerSafeSpots } from "./geometry";

vi.setConfig({ testTimeout: 5000 });

it("keeps unavailable or central positions unknown", () => {
  expect(actorDirection("", 80)).toBeUndefined();
  expect(actorDirection(undefined, 80)).toBeUndefined();
  expect(actorDirection(100, 100)).toBeUndefined();
  expect(actorDirection(100, 80)).toBe("N");
});
it.each(["N", "E", "S", "W"] as const)("rotates all four tower combos from %s", (boss) => {
  for (const [id, first, last, move] of [
    ["9AE8", 2, 6, true],
    ["9AE9", 2, 2, false],
    ["9AEA", 6, 2, true],
    ["9AEB", 6, 6, false],
  ] as const) {
    const expected = [rotate8(boss, first - 1), rotate8(boss, first + 1)];
    const result = towerSafeSpots(boss, id);
    expect(result).toBeDefined();
    expect(new Set([result?.firstDir1, result?.firstDir2])).toEqual(new Set(expected));
    expect(result?.secondDir).toBe(rotate8(boss, last));
    expect(result?.move).toBe(move);
  }
});
function sourceSafeSpots(mine: number, other: number, mist?: number) {
  // Retain the upstream index algorithm as an independent comparison to compass geometry.
  let first = Array.from({ length: 8 }, (_, index) => index);
  const hits = Array<number>(8).fill(0);
  for (let index = 0; index < 3; index += 1) {
    first = first.filter((spot) => spot !== (mine + 3 + index) % 8);
  }
  for (let index = 0; index < 5; index += 1) {
    const hit = (other + 6 + index) % 8;
    first = first.filter((spot) => spot !== hit);
    hits[hit] = (hits[hit] ?? 0) + 1;
    const myHit = (mine + 6 + index) % 8;
    hits[myHit] = (hits[myHit] ?? 0) + 1;
  }
  if (mist !== undefined) {
    first = first.filter((spot) => spot !== (mist + 4) % 8);
  }
  const last = hits.findIndex((count) => count === 0);
  return first.length === 0 || last === -1
    ? undefined
    : { first: first.map((index) => directions8[index]), last: directions8[(last + 4) % 8] };
}

it("matches the source clone calculation for every cardinal pair and mist direction", () => {
  for (const mine of [0, 2, 4, 6]) {
    for (const other of [0, 2, 4, 6]) {
      for (const mist of [undefined, 0, 2, 4, 6]) {
        const myCleave = directions8[mine];
        const otherCleave = directions8[other];
        if (myCleave === undefined || otherCleave === undefined) {
          throw new Error("Missing direction");
        }
        const actual = cloneSafeSpots(
          { id: "mine", cleave: myCleave },
          { id: "other", cleave: otherCleave },
          mist === undefined ? undefined : directions8[mist],
        );
        expect(actual).toEqual(sourceSafeSpots(mine, other, mist));
      }
    }
  }
});
