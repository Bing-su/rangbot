import { driver, extraCast } from "$project/tests/helpers/r9s";
import { expect, it, vi } from "vite-plus/test";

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

it.each(["B377", "B379", "B37B", "B37D"])(
  "combines %s with all four boss headings and all six coffin pairs",
  (id) => {
    const lanes = [90, 97, 102, 110];
    for (const heading of [0, Math.PI / 2, Math.PI, -Math.PI / 2]) {
      for (let first = 0; first < lanes.length; first += 1) {
        for (let second = first + 1; second < lanes.length; second += 1) {
          const test = driver();
          test.log(100, extraCast("B368", lanes[first]));
          test.log(101, extraCast("B368", lanes[second]));
          test.log(200, extraCast(id, 100, 100, heading));
          const result = test.tick(500);
          expect(result.alerts).toHaveLength(1);
          expect(result.alerts[0]?.messageKey).toBe(
            id === "B379" || id === "B37D" ? "halfMoonCombinedBig" : "halfMoonCombined",
          );
          expect(result.sharedState).toMatchObject({ coffins: [] });
          expect(result.contentFailures).toEqual([]);
        }
      }
    }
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
