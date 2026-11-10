import { control, driver, move, position, wipe } from "$project/tests/helpers/r9s";
import { expect, it, vi } from "vite-plus/test";

import { batDestination } from "./bats";

vi.setConfig({ testTimeout: 5000 });

it.each([
  [100, 94, Math.PI / 2, "inner", "E"],
  [100, 92, Math.PI / 2, "middle", "E"],
  [106, 100, 0, "inner", "S"],
  [100, 106, -Math.PI / 2, "inner", "W"],
  [94, 100, Math.PI, "inner", "N"],
  [100, 94, -Math.PI / 2, "inner", "W"],
  [106, 100, Math.PI, "inner", "N"],
  [100, 106, Math.PI / 2, "inner", "E"],
  [94, 100, 0, "inner", "S"],
] as const)("projects bat %s,%s heading %s to %s/%s", (x, y, heading, ring, direction) => {
  expect(batDestination({ x, y, heading })).toEqual({ ring, direction });
});

it.each([84, 80])("does not calculate an unused outer bat destination at y=%s", (y) => {
  expect(batDestination({ x: 100, y, heading: Math.PI / 2 })).toBeUndefined();
});

it.each([position, move])(
  "uses the latest position and heading from %s without copying it into content state",
  (placement) => {
    const test = driver();
    const initial = test.log(100, placement("400000a0", 100, 94, Math.PI / 2));
    const moved = test.log(200, placement("400000A0", 106, 100, 0));
    expect(moved.sharedState).toBe(initial.sharedState);
    expect(test.log(300, control("400000a0")).sharedState).toMatchObject({
      bats: { inner: [{ actorId: "400000A0", direction: "S" }] },
    });
  },
);

it("collects, sorts and retains each ring through the source delay and duration", () => {
  const test = driver();
  const placements = [
    ["40000010", 106, 100, 0],
    ["40000011", 100, 94, Math.PI / 2],
    ["40000012", 110, 100, 0],
    ["40000013", 100, 90, Math.PI / 2],
    ["40000014", 100, 110, -Math.PI / 2],
    ["40000015", 120, 100, 0],
  ] as const;
  for (const [id, x, y, heading] of placements) {
    test.log(100, position(id, x, y, heading));
  }
  for (const [id] of placements) {
    test.log(200, control(id));
  }
  expect(test.tick(4299).alerts).toEqual([]);
  const inner = test.tick(4300);
  expect(inner.alerts).toMatchObject([
    {
      messageKey: "batsInner",
      severity: "info",
      durationMs: 5500,
      values: { first: "E", second: "S" },
    },
  ]);
  expect(inner.sharedState).toMatchObject({
    bats: { inner: [{ actorId: "40000010" }, { actorId: "40000011" }] },
  });
  expect(test.tick(9900).alerts).toMatchObject([
    { messageKey: "batsMiddle", durationMs: 3400, values: { first: "E", second: "S", third: "W" } },
  ]);
  const outer = test.tick(13400);
  expect(outer.alerts).toMatchObject([
    { messageKey: "goMiddle", severity: "alert", durationMs: 3400 },
  ]);
  expect(outer.sharedState).toBe(inner.sharedState);
});

it("leaves shared state unchanged for outer bat collection and the fixed middle warning", () => {
  const test = driver();
  test.log(100, position("40000010", 100, 80, Math.PI / 2));
  const started = test.log(200, control("40000010"));
  expect(test.log(300, control("40000010")).sharedState).toBe(started.sharedState);
  expect(test.tick(4300).alerts).toMatchObject([{ messageKey: "batsUncertain" }]);
  const middle = test.tick(9900);
  expect(middle.alerts).toMatchObject([{ messageKey: "batsUncertain" }]);
  expect(test.tick(13399).alerts).toEqual([]);
  const outer = test.tick(13400);
  expect(outer.alerts).toMatchObject([
    { messageKey: "goMiddle", severity: "alert", dueMs: 13400, durationMs: 3400 },
  ]);
  expect(outer.sharedState).toBe(middle.sharedState);
});

it("uses general guidance when a bat is missing and rejects stale, removed or previous-pull evidence", () => {
  for (const scenario of ["missing", "stale", "removed", "wipe"] as const) {
    const test = driver();
    if (scenario !== "missing") {
      test.log(100, position("40000010", 100, 94, Math.PI / 2));
    }
    if (scenario === "wipe") {
      test.log(200, wipe);
    } else if (scenario === "removed") {
      test.log(200, "RemoveCombatant 04:40000010:Bat:00:64:0000:00::1:1:1:1:0:0:0:0:100:94:0:0");
    }
    const at = scenario === "stale" ? 30101 : 300;
    const tracked = test.log(at, control("40000010"));
    expect(tracked.ruleTrace).toContainEqual(
      expect.objectContaining({ reason: "insufficientEvidence" }),
    );
    expect(test.tick(at + 4100).alerts).toMatchObject([{ messageKey: "batsUncertain" }]);
  }
});

it("ignores player movement and unrelated control parameters, and cancels delayed warnings on wipe", () => {
  const test = driver();
  expect(test.log(100, position("10FF0001", 100, 94)).sharedState).toEqual({});
  test.log(200, control("10FF0001"));
  test.log(300, control("40000010").replace("11D1", "11D2"));
  expect(test.tick(14000).alerts).toEqual([]);
  test.log(15000, control("40000010"));
  test.log(15100, wipe);
  expect(test.tick(30000).alerts).toEqual([]);
});

it("deduplicates actor IDs and keeps one pending announcement across a delayed duplicate", () => {
  const test = driver();
  test.log(100, position("400000a0", 100, 94, Math.PI / 2));
  test.log(100, position("400000b0", 106, 100, 0));
  const collected = test.log(200, control("400000a0"));
  expect(test.log(300, control("400000A0")).sharedState).toBe(collected.sharedState);
  test.log(400, control("400000b0"));
  test.log(1500, control("400000A0"));
  expect(test.tick(4300).alerts).toMatchObject([
    { messageKey: "batsInner", values: { first: "E", second: "S" } },
  ]);
  expect(test.tick(5600).alerts).toEqual([]);
});

it.each(["missing", "extra", "conflicting"])(
  "avoids directional guidance for %s bat observations",
  (scenario) => {
    const test = driver();
    test.log(100, position("40000010", 100, 94, Math.PI / 2));
    test.log(200, control("40000010"));
    if (scenario !== "missing") {
      test.log(300, position("40000011", 106, 100, 0));
      test.log(400, control("40000011"));
    }
    if (scenario === "extra") {
      test.log(500, position("40000012", 100, 106, -Math.PI / 2));
      test.log(600, control("40000012"));
    }
    if (scenario === "conflicting") {
      test.log(500, position("40000010", 106, 100, 0));
      test.log(600, control("40000010"));
      test.log(700, position("40000010", 100, 94, Math.PI / 2));
      test.log(800, control("40000010"));
    }
    const result = test.tick(4300);
    expect(result.alerts).toMatchObject([{ messageKey: "batsUncertain", durationMs: 5500 }]);
    expect(result.ruleTrace).toContainEqual(
      expect.objectContaining({ reason: "insufficientEvidence" }),
    );
    expect(result.alerts[0]?.values).toBeUndefined();
    expect(result.contentFailures).toEqual([]);
  },
);

it("does not rearm an already announced ring on a late duplicate", () => {
  const test = driver();
  test.log(100, position("40000010", 100, 94, Math.PI / 2));
  test.log(100, position("40000011", 106, 100, 0));
  test.log(200, control("40000010"));
  test.log(300, control("40000011"));
  expect(test.tick(4300).alerts).toMatchObject([{ messageKey: "batsInner" }]);
  test.log(4500, control("40000010"));
  expect(test.tick(8600).alerts).toEqual([]);
});

it("does not count one actor in two rings after conflicting position evidence", () => {
  const test = driver();
  test.log(100, position("40000010", 100, 94, Math.PI / 2));
  test.log(200, control("40000010"));
  test.log(300, position("40000010", 100, 90, Math.PI / 2));
  test.log(400, control("40000010"));
  test.log(500, position("40000011", 106, 100, 0));
  test.log(600, control("40000011"));
  expect(test.tick(4300).alerts).toMatchObject([{ messageKey: "batsUncertain" }]);
});

it("starts a fresh collection for the next occurrence even when actor IDs are reused", () => {
  const test = driver();
  test.log(100, position("40000010", 100, 94, Math.PI / 2));
  test.log(100, position("40000011", 106, 100, 0));
  test.log(200, control("40000010"));
  test.log(300, control("40000011"));
  test.tick(16800);
  test.log(20000, position("40000010", 100, 94, -Math.PI / 2));
  test.log(20000, position("40000011", 106, 100, Math.PI));
  test.log(20100, control("40000010"));
  test.log(20200, control("40000011"));
  const result = test.tick(24200);
  expect(result.alerts).toMatchObject([
    { messageKey: "batsInner", values: { first: "N", second: "W" } },
  ]);
  expect(result.contentFailures).toEqual([]);
});
