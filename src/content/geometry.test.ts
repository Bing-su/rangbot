import { assert, integer, property } from "fast-check";
import { expect, it, vi } from "vite-plus/test";

import {
  bearingRadians,
  cardinals,
  direction16,
  direction4,
  direction8,
  directions16,
  directions8,
  distance2d,
  headingBearingRadians,
  intercardinals,
  isCardinal,
  rotate16,
  rotate8,
} from "./geometry";

vi.setConfig({ testTimeout: 5000 });

it("partitions compass directions in clockwise order", () => {
  expect(directions8.filter(isCardinal)).toEqual(cardinals);
  expect(directions8.filter((direction) => !isCardinal(direction))).toEqual(intercardinals);
  expect(cardinals).toEqual(["N", "E", "S", "W"]);
  expect(intercardinals).toEqual(["NE", "SE", "SW", "NW"]);
});

it("uses north zero and clockwise bearings independently of log heading", () => {
  expect(bearingRadians({ x: 100, y: 100 }, { x: 100, y: 100 })).toBeUndefined();
  for (const [x, y, direction] of [
    [0, -1, "N"],
    [1, 0, "E"],
    [0, 1, "S"],
    [-1, 0, "W"],
  ] as const) {
    const bearing = bearingRadians({ x: 0, y: 0 }, { x, y });
    if (bearing === undefined) {
      throw new Error("Distinct points require a bearing");
    }
    expect(direction8(bearing)).toBe(direction);
  }
  expect(
    [Math.PI, Math.PI / 2, 0, -Math.PI / 2].map((heading) =>
      direction8(headingBearingRadians(heading)),
    ),
  ).toEqual(["N", "E", "S", "W"]);
  expect(distance2d({ x: 1, y: 2 }, { x: 4, y: 6 })).toBe(5);
});

it("chooses clockwise at every half sector including wrapped turns", () => {
  for (const count of [8, 16]) {
    for (let sector = 0; sector < count; sector += 1) {
      for (const turns of [-3, -1, 0, 1, 3]) {
        const bearing = ((sector + 0.5) / count + turns) * Math.PI * 2;
        const expected = (sector + 1) % count;
        expect(count === 8 ? direction8(bearing) : direction16(bearing)).toBe(
          (count === 8 ? directions8 : directions16)[expected],
        );
      }
    }
  }
});

it("rounds to the nearest cardinal and breaks exact ties clockwise", () => {
  for (const [boundary, before, after] of [
    [45, "N", "E"],
    [135, "E", "S"],
    [225, "S", "W"],
    [315, "W", "N"],
  ] as const) {
    const angle = (boundary * Math.PI) / 180;
    expect(direction4(angle - 1e-8)).toBe(before);
    expect(direction4(angle)).toBe(after);
    expect(direction4(angle + 1e-8 - Math.PI * 2)).toBe(after);
  }
});

it("rotation is reversible for any whole number of steps", () => {
  assert(
    property(integer({ min: -10000, max: 10000 }), (steps) => {
      for (const direction of directions8) {
        expect(rotate8(rotate8(direction, steps), -steps)).toBe(direction);
      }
      for (const direction of directions16) {
        expect(rotate16(rotate16(direction, steps), -steps)).toBe(direction);
      }
    }),
  );
});
