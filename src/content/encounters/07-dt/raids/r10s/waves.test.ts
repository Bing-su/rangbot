import {
  cast,
  combatant,
  driver,
  extraCast,
  position,
  tether,
  wipe,
} from "$project/tests/helpers/r10s";
import { waveDirection } from "$src/content/encounters/07-dt/raids/xtremes-wave";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const directions = [
  { x: 100, y: 80, wave: "N", cone: "S" },
  { x: 120, y: 100, wave: "E", cone: "W" },
  { x: 100, y: 120, wave: "S", cone: "N" },
  { x: 80, y: 100, wave: "W", cone: "E" },
] as const;

it.each(directions)("uses $wave waves from both position sources", ({ x, y, wave, cone }) => {
  for (const placed of [position("40000010", x, y), combatant("Add", "40000010", x, y)]) {
    const test = driver();
    test.log(100, cast("B381"));
    test.log(200, tether());
    test.log(250, placed);
    expect(test.tick(299).alerts).toEqual([]);
    const result = test.tick(300);
    expect(result.alerts).toMatchObject([
      { messageKey: "waveCone", severity: "info", durationMs: 10200, values: { wave, cone } },
    ]);
    expect(result.contentFailures).toEqual([]);
    test.log(400, tether());
    expect(test.tick(500).alerts).toEqual([]);
  }
});

it.each(["ActorSetPos", "AddedCombatant"] as const)(
  "keeps shared state stable on repeated %s while using the latest world position",
  (kind) => {
    const test = driver();
    test.log(10, cast("B381"));
    const first = test.log(
      100,
      kind === "ActorSetPos"
        ? position("400000a0", 100, 80)
        : combatant("Add", "400000a0", 100, 80),
    );
    const repeated = test.log(
      200,
      kind === "ActorSetPos"
        ? position("400000A0", 120, 100)
        : combatant("Add", "400000A0", 120, 100),
    );
    expect(repeated.sharedState).toBe(first.sharedState);
    test.log(300, tether("400000A0"));
    expect(test.tick(400).alerts).toMatchObject([
      { messageKey: "waveCone", values: { wave: "E", cone: "W" } },
    ]);
  },
);

it.each([
  [120, 80, "E"],
  [120, 120, "S"],
  [80, 120, "W"],
  [80, 80, "N"],
] as const)("rounds intercardinal %s/%s to clockwise cardinal %s", (x, y, expected) => {
  expect(waveDirection(x, y)).toBe(expected);
});

it.each(directions)(
  "keeps the perpendicular Take-off thresholds for a $wave wave",
  ({ x, y, wave }) => {
    for (const { coordinate, horizontalAvoid, verticalAvoid } of [
      { coordinate: 94.9, horizontalAvoid: "N", verticalAvoid: "W" },
      { coordinate: 95, horizontalAvoid: "middle", verticalAvoid: "middle" },
      { coordinate: 100, horizontalAvoid: "middle", verticalAvoid: "middle" },
      { coordinate: 105, horizontalAvoid: "middle", verticalAvoid: "middle" },
      { coordinate: 105.1, horizontalAvoid: "S", verticalAvoid: "E" },
    ]) {
      const test = driver();
      test.log(100, position("40000010", x, y));
      test.log(200, tether());
      test.tick(300);
      const horizontal = wave === "E" || wave === "W";
      test.log(400, extraCast(horizontal ? 100 : coordinate, horizontal ? coordinate : 100));
      expect(test.tick(1399).alerts).toEqual([]);
      const avoid = horizontal ? horizontalAvoid : verticalAvoid;
      expect(test.tick(1400).alerts).toMatchObject([
        { messageKey: "sickSwell", severity: "alert", dueMs: 1400, values: { wave, avoid } },
      ]);
    }
  },
);

it("keeps the first snaking hint tied to its own target across overlapping tethers", () => {
  const test = driver();
  test.log(10, cast("B381"));
  test.log(20, position("40000010", 100, 80));
  test.log(30, position("40000011", 120, 100));
  const first = test.log(100, tether("40000010"));
  const second = test.log(150, tether("40000011"));
  expect(second.logRuleState.size).toBe(first.logRuleState.size);
  const firstWave = test.tick(200);
  expect(firstWave.sharedState?.waveDirection).toBe("N");
  expect(firstWave.alerts).toMatchObject([
    { messageKey: "waveCone", values: { wave: "N", cone: "S" } },
  ]);
  expect(test.tick(250).sharedState?.waveDirection).toBe("E");
  test.log(300, extraCast(100, 80));
  expect(test.tick(1300).alerts).toMatchObject([
    { messageKey: "sickSwell", values: { wave: "E", avoid: "N" } },
  ]);
});

it("does not invent a direction at the arena center", () => {
  expect(waveDirection(100, 100)).toBeUndefined();
  const test = driver();
  test.log(100, position("40000010", 100, 100));
  test.log(200, tether());
  test.tick(300);
  test.log(400, extraCast(80, 100));
  const result = test.tick(1400);
  expect(result.alerts).toMatchObject([{ messageKey: "swellUnknown" }]);
  expect(result.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
});

it.each(["missing", "stale", "removed", "previous-pull"])(
  "rejects %s position evidence",
  (kind) => {
    const test = driver();
    if (kind !== "missing") {
      test.log(100, position("40000010", 100, 80));
    }
    if (kind === "removed") {
      test.log(150, combatant("Remove", "40000010", 100, 80));
    }
    if (kind === "previous-pull") {
      test.log(150, wipe);
    }
    const at = kind === "stale" ? 30201 : 200;
    test.log(at, tether());
    expect(test.tick(at + 100).ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
    test.log(at + 200, extraCast(80, 100));
    expect(test.tick(at + 1200).alerts).toMatchObject([{ messageKey: "swellUnknown" }]);
  },
);

it("withdraws an old wave direction if the new tether has no usable position", () => {
  const test = driver();
  test.log(100, position("40000010", 100, 80));
  test.log(200, tether());
  test.tick(300);
  test.log(400, tether("40000011"));
  test.tick(500);
  test.log(600, extraCast(80, 100));
  expect(test.tick(1600).alerts).toMatchObject([{ messageKey: "swellUnknown" }]);
});

it.each(["sourceLost", "zoneExit"] as const)("cancels delayed guidance on %s", (kind) => {
  const test = driver();
  test.log(100, cast("B381"));
  test.log(200, position("40000010", 100, 80));
  test.log(300, tether());
  test.log(350, extraCast(80, 100));
  if (kind === "zoneExit") {
    test.log(375, "Territory 01:123:Other");
  } else {
    test.next({ kind, elapsedMs: 375 });
  }
  expect(test.tick(1500).alerts).toEqual([]);
});
