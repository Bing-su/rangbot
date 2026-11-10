import { control, driver, position, wipe } from "$project/tests/helpers/r11s";
import { expect, it, vi } from "vite-plus/test";

import { weaponOrder } from "./weapons";

vi.setConfig({ testTimeout: 5000 });
const weapons = [
  { id: "40000010", type: "healerGroups", x: 100, y: 80, heading: 0 },
  { id: "40000011", type: "stack", x: 120, y: 100, heading: Math.PI / 4 },
  { id: "40000012", type: "protean", x: 80, y: 100, heading: 0 },
] as const;
const params = ["11D1", "11D2", "11D3"] as const;

function collect(test: ReturnType<typeof driver>, at: number) {
  for (const [index, weapon] of weapons.entries()) {
    test.log(at + index, position(weapon.id, weapon.x, weapon.y, weapon.heading));
  }
  for (const [index, weapon] of weapons.entries()) {
    test.log(at + 10 + index, control(weapon.id, params[index] ?? "11D1"));
  }
}

it("orders weapon axes independently of packet order", () => {
  for (const candidates of [
    weapons,
    [weapons[2], weapons[0], weapons[1]],
    [weapons[1], weapons[2], weapons[0]],
  ]) {
    expect(weaponOrder(candidates)?.map((weapon) => weapon.type)).toEqual([
      "healerGroups",
      "stack",
      "protean",
    ]);
  }
  expect(weaponOrder([])).toBeUndefined();
  expect(weaponOrder(weapons.slice(0, 2))).toBeUndefined();
});

it("collects both normal sequences, calls the second early, and delays it 10.6 seconds", () => {
  const test = driver();
  collect(test, 100);
  expect(test.tick(211).alerts).toEqual([]);
  expect(test.tick(212).alerts).toMatchObject([
    {
      messageKey: "weaponOrder",
      durationMs: 20900,
      values: { first: "healerGroups", second: "stack", third: "protean" },
    },
  ]);
  expect(test.log(1000, control("40000010", "11D1")).alerts).toMatchObject([
    { messageKey: "weaponEarly", values: { direction: "N", mechanic: "healerGroups" } },
  ]);
  test.log(1001, control("40000011", "11D2"));
  test.log(1002, control("40000012", "11D3"));
  expect(test.tick(11601).alerts).toEqual([]);
  expect(test.tick(11602).alerts).toMatchObject([{ messageKey: "weaponOrder" }]);
  expect(test.tick(12000).contentFailures).toEqual([]);
});

it("preserves all six ultimate delays, durations and movement suffixes", () => {
  const test = driver();
  collect(test, 100);
  test.tick(212);
  collect(test, 1000);
  test.tick(11612);
  let at = 12000;
  const timings = [
    [0, 8700, "weaponTypehealerGroups"],
    [4700, 5100, "weaponTypestack"],
    [5800, 5100, "weaponMove"],
    [6900, 5100, "weaponMove"],
    [8000, 5100, "weaponTypestack"],
    [9100, 5100, "weaponBait"],
  ] as const;
  for (const [index, [delay, durationMs, messageKey]] of timings.entries()) {
    let result = test.log(at, control(`4000002${index}`, params[index % 3] ?? "11D1"));
    if (delay > 0) {
      const early = test.tick(at + delay - 1);
      if (early.alerts.length !== 0) {
        throw new Error("Ultimate warning arrived early");
      }
      result = test.tick(at + delay);
    }
    expect(result.alerts).toMatchObject([{ messageKey, durationMs, countdownMs: durationMs }]);
    at += delay + 100;
  }
});

it("selects movement and gust bait from execution state when Ultimate calls overlap", () => {
  const test = driver();
  collect(test, 100);
  test.tick(212);
  collect(test, 1000);
  test.tick(11612);
  test.log(12000, control("40000020", "11D1"));
  test.log(13000, control("40000021", "11D3"));
  test.log(14000, control("40000022", "11D3"));
  expect(test.tick(17700).alerts).toMatchObject([
    { messageKey: "weaponTypeprotean", durationMs: 5100, countdownMs: 5100 },
  ]);
  expect(test.tick(18700).alerts).toMatchObject([
    { messageKey: "weaponMove", durationMs: 5100, countdownMs: 5100 },
  ]);
  test.log(19000, control("40000023", "11D3"));
  test.log(20000, control("40000024", "11D3"));
  test.log(21000, control("40000025", "11D3"));
  expect(test.tick(25900).alerts).toMatchObject([{ messageKey: "weaponMove" }]);
  expect(test.tick(26900).alerts).toMatchObject([{ messageKey: "weaponMove" }]);
  expect(test.tick(27900).alerts).toMatchObject([
    { messageKey: "weaponBait", durationMs: 5100, countdownMs: 5100 },
  ]);
});

it("rejects missing and stale weapon positions and cancels pending sequences on wipe", () => {
  const absent = driver();
  absent.log(100, control("40000010", "11D1"));
  expect(absent.tick(200).ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
  const stale = driver();
  stale.log(100, position("40000010", 100, 80));
  stale.log(30200, control("40000010", "11D1"));
  expect(stale.tick(30300).alerts).toEqual([]);
  const reset = driver();
  collect(reset, 100);
  reset.log(150, wipe);
  expect(reset.tick(300).alerts).toEqual([]);
  collect(reset, 400);
  expect(reset.tick(512).alerts).toMatchObject([{ messageKey: "weaponOrder" }]);
});

it("does not reuse a previous pull's world positions after a wipe", () => {
  const test = driver();
  collect(test, 100);
  test.tick(212);
  test.log(300, wipe);
  for (const [index, weapon] of weapons.entries()) {
    test.log(400 + index, control(weapon.id, params[index] ?? "11D1"));
  }
  expect(test.tick(502).alerts).toEqual([]);
  collect(test, 600);
  expect(test.tick(712).alerts).toMatchObject([{ messageKey: "weaponOrder" }]);
});
