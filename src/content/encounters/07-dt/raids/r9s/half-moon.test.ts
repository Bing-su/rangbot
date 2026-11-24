import { driver, extraCast } from "$project/tests/helpers/r9s";
import { expect, it, vi } from "vite-plus/test";

import { resolveCoffinLanes } from "./half-moon";

vi.setConfig({ testTimeout: 5000 });

it.each([
  ["B377", "global.rightThenLeft"],
  ["B37B", "global.leftThenRight"],
  ["B379", "halfMoonBig"],
  ["B37D", "halfMoonBig"],
])("handles %s without two collected coffin lanes", (id, messageKey) => {
  const test = driver();
  test.log(100, extraCast(id));
  expect(test.tick(399).alerts).toEqual([]);
  expect(test.tick(400).alerts).toMatchObject([{ messageKey, severity: "alert", dueMs: 400 }]);
});

it.each(["B368", "B369", "B36A"])(
  "collects exactly two %s casts before suppression starts",
  (id) => {
    const test = driver();
    test.log(100, extraCast(id, 90));
    test.log(101, extraCast(id, 105));
    test.log(102, extraCast(id, 97));
    test.log(200, extraCast("B377", 100, 100, Math.PI));
    const result = test.tick(500);
    expect(result.alerts).toMatchObject([
      {
        messageKey: "halfMoonCombined",
        values: { first: "S", second: "N", coffin1: "inside", coffin2: "outside" },
      },
    ]);
    expect(result.sharedState).toMatchObject({ coffins: [] });
  },
);

it.each(["B377", "B379"])("consumes incomplete coffin evidence after %s", (id) => {
  const test = driver();
  test.log(100, extraCast("B368", 90));
  test.log(200, extraCast(id));
  expect(test.tick(500).sharedState).toMatchObject({ coffins: [] });
  test.log(10000, extraCast("B368", 110));
  test.log(10100, extraCast("B377"));
  expect(test.tick(10399).alerts).toEqual([]);
  expect(test.tick(10400).alerts).toMatchObject([
    { messageKey: "global.rightThenLeft", severity: "alert", dueMs: 10400 },
  ]);
  test.log(20000, extraCast("B368", 97));
  test.log(20001, extraCast("B368", 102));
  test.log(20100, extraCast("B377"));
  expect(test.tick(20400).alerts).toMatchObject([
    {
      messageKey: "halfMoonCombined",
      dueMs: 20400,
      values: { first: "N", second: "S", coffin1: "outside", coffin2: "inside" },
    },
  ]);
  expect(test.failures).toEqual([]);
});

it.each([
  [94.9, "outerWest"],
  [95, "innerWest"],
  [99.9, "innerWest"],
  [100, "innerEast"],
  [104.9, "innerEast"],
  [105, "outerEast"],
])("uses the source coffin lane boundary at x=%s", (x, lane) => {
  expect(driver().log(100, extraCast("B368", x)).sharedState).toMatchObject({ coffins: [lane] });
});

// Danger lanes, then safe lanes for N/S, W/E and E/W movements. Empty sides stay unknown.
const coffinPairs = [
  [90, 97, ["innerEast", "innerWest"], ["unknown", "unknown"], ["innerEast", "innerWest"]],
  [90, 102, ["innerWest", "innerEast"], ["inside", "inside"], ["outside", "outside"]],
  [90, 110, ["inside", "outside"], ["inside", "outside"], ["inside", "outside"]],
  [97, 102, ["outside", "inside"], ["outside", "inside"], ["outside", "inside"]],
  [97, 110, ["innerEast", "innerWest"], ["outside", "outside"], ["inside", "inside"]],
  [102, 110, ["innerWest", "innerEast"], ["innerWest", "innerEast"], ["unknown", "unknown"]],
] as const;
const combinations = coffinPairs.flatMap(([firstX, secondX, northSouth, westEast, eastWest]) =>
  [
    { heading: 0, first: "N", second: "S", safe: northSouth },
    { heading: Math.PI, first: "S", second: "N", safe: northSouth },
    { heading: Math.PI / 2, first: "W", second: "E", safe: westEast },
    { heading: -Math.PI / 2, first: "E", second: "W", safe: eastWest },
  ].map(({ heading, first, second, safe }) => ({ firstX, secondX, heading, first, second, safe })),
);
const lanes = { 90: "outerWest", 97: "innerWest", 102: "innerEast", 110: "outerEast" } as const;
it.each(combinations)("resolves lanes $firstX/$secondX towards $first then $second", (scenario) => {
  const { firstX, secondX, heading, first, second, safe } = scenario;
  expect(resolveCoffinLanes(heading, [lanes[firstX], lanes[secondX]])).toEqual({
    first,
    second,
    coffin1: safe[0],
    coffin2: safe[1],
  });
});
it.each([
  {
    id: "B377",
    messageKey: "halfMoonCombined",
    coffins: [90, 97],
    heading: 0,
    values: { first: "N", second: "S", coffin1: "innerEast", coffin2: "innerWest" },
  },
  {
    id: "B379",
    messageKey: "halfMoonCombinedBig",
    coffins: [90, 102],
    heading: Math.PI,
    values: { first: "S", second: "N", coffin1: "innerWest", coffin2: "innerEast" },
  },
  {
    id: "B37B",
    messageKey: "halfMoonCombined",
    coffins: [97, 110],
    heading: Math.PI / 2,
    values: { first: "W", second: "E", coffin1: "outside", coffin2: "outside" },
  },
  {
    id: "B37D",
    messageKey: "halfMoonCombinedBig",
    coffins: [102, 110],
    heading: -Math.PI / 2,
    values: { first: "E", second: "W", coffin1: "unknown", coffin2: "unknown" },
  },
] as const)(
  "delivers and consumes the combined instruction for $id",
  ({ id, messageKey, coffins: [firstX, secondX], heading, values }) => {
    const test = driver();
    test.log(100, extraCast("B368", firstX));
    test.log(101, extraCast("B368", secondX));
    test.log(200, extraCast(id, 100, 100, heading));
    expect(test.tick(499).alerts).toEqual([]);
    const result = test.tick(500);
    expect(result.alerts).toMatchObject([{ messageKey, dueMs: 500, values }]);
    expect(result.sharedState).toMatchObject({ coffins: [] });
    expect(result.contentFailures).toEqual([]);
  },
);

it("does not turn an empty coffin candidate set into a false inside instruction", () => {
  const test = driver();
  test.log(100, extraCast("B368", 90));
  test.log(101, extraCast("B368", 97));
  test.log(200, extraCast("B377", 100, 100, Math.PI / 2));
  expect(test.tick(500).alerts).toMatchObject([
    { values: { first: "W", second: "E", coffin1: "unknown" } },
  ]);
});
