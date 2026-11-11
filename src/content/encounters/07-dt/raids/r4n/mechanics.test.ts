import { expect, it, vi } from "vite-plus/test";

import { cleaveSafeDirection, collapseCleaves, witchHunt } from "./mechanics";
vi.setConfig({ testTimeout: 5000 });
it.each([
  [Math.PI, "E", "W"],
  [Math.PI / 2, "S", "N"],
  [0, "W", "E"],
  [-Math.PI / 2, "N", "S"],
] as const)("maps heading %s to left/right cleave safe halves", (heading, left, right) => {
  expect(cleaveSafeDirection(heading, "left")).toBe(left);
  expect(cleaveSafeDirection(heading, "right")).toBe(right);
});
it("collapses compatible cardinal halves without reordering a mixed sequence", () => {
  expect(collapseCleaves(["N", "E", "N"])).toEqual(["NE"]);
  expect(collapseCleaves(["S", "E"])).toEqual(["SE"]);
  expect(collapseCleaves(["S", "W"])).toEqual(["SW"]);
  expect(collapseCleaves(["N", "W"])).toEqual(["NW"]);
  expect(collapseCleaves(["N"])).toEqual(["N"]);
  expect(collapseCleaves(["E", "W", "E"])).toEqual(["E", "W", "E"]);
});
it.each([
  [95, 95, 105, 95, "SW", true],
  [95, 95, 95, 105, "SW", true],
  [80, 80, 120, 80, "N", false],
  [80, 80, 80, 120, "N", false],
  [105, 95, 95, 95, "SE", true],
  [120, 80, 80, 80, "N", false],
] as const)(
  "preserves source Witch Hunt guidance from (%s,%s) to (%s,%s)",
  (x1, y1, x2, y2, direction, outToIn) => {
    expect(witchHunt({ x: x1, y: y1 }, { x: x2, y: y2 })).toEqual({ direction, outToIn });
  },
);
it("rejects a repeated observation instead of choosing a rotation", () => {
  expect(witchHunt({ x: 80, y: 80 }, { x: 80, y: 80 })).toBeUndefined();
});
