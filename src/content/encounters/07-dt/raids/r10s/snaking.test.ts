import { driver, mapEffect } from "$project/tests/helpers/r10s";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const waters = [
  { flag: "00020001", mechanic: "protean" },
  { flag: "00200010", mechanic: "stack" },
  { flag: "00800040", mechanic: "buster" },
] as const;
const fires = [
  { flag: "02000100", mechanic: "protean" },
  { flag: "08000400", mechanic: "stack" },
  { flag: "20001000", mechanic: "buster" },
] as const;

it.each(waters)(
  "pairs water $mechanic with every fire mechanic in either arrival order",
  (water) => {
    for (const fire of fires) {
      for (const waterFirst of [false, true]) {
        const test = driver();
        const first = waterFirst ? water.flag : fire.flag;
        const second = waterFirst ? fire.flag : water.flag;
        expect(test.log(100, mapEffect(first)).alerts).toEqual([]);
        const paired = test.log(101, mapEffect(second));
        expect(paired.alerts).toMatchObject([
          {
            messageKey: "snakingPair",
            severity: "info",
            durationMs: 6000,
            values: {
              firstElement: "water",
              firstMechanic: water.mechanic,
              secondElement: "fire",
              secondMechanic: fire.mechanic,
            },
          },
        ]);
        expect(paired.contentFailures).toEqual([]);
        expect(test.log(200, mapEffect(water.flag)).alerts).toEqual([]);
      }
    }
  },
);

it("preserves early counts and later healer, tank, melee and ranged swaps", () => {
  const test = driver();
  let at = 0;
  const pair = (water: string, fire = "02000100") => {
    test.log((at += 1), mapEffect(water));
    return test.log((at += 1), mapEffect(fire));
  };
  for (let count = 1; count <= 4; count += 1) {
    expect(pair("00200010").alerts).toMatchObject([{ messageKey: "snakingPair" }]);
  }
  // A fire buster after the first four sets does not advance the swap rotation.
  expect(pair("00800040", "20001000").alerts).toMatchObject([{ messageKey: "snakingPair" }]);
  expect(pair("00200010").alerts).toMatchObject([
    { messageKey: "snakingSwap", values: { mechanic: "stack", role: "healer" } },
  ]);
  expect(pair("00800040", "20001000").alerts).toMatchObject([
    { messageKey: "snakingSwap", values: { mechanic: "buster", role: "tank" } },
  ]);
  expect(pair("00020001").alerts).toMatchObject([
    { messageKey: "snakingSwap", values: { mechanic: "protean", role: "melee" } },
  ]);
  expect(pair("00800040", "20001000").alerts).toMatchObject([
    { messageKey: "snakingSwap", values: { mechanic: "buster", role: "tank" } },
  ]);
  expect(pair("00200010").alerts).toMatchObject([
    { messageKey: "snakingSwap", values: { mechanic: "stack", role: "ranged" } },
  ]);
});

it.each([false, true])("advances all four opening busters with water-first=%s", (waterFirst) => {
  const test = driver();
  let at = 0;
  for (let round = 1; round <= 4; round += 1) {
    const first = waterFirst ? "00200010" : "20001000";
    const second = waterFirst ? "20001000" : "00200010";
    test.log((at += 1), mapEffect(first));
    const result = test.log((at += 1), mapEffect(second));
    expect(result.alerts).toMatchObject([{ messageKey: "snakingPair" }]);
  }
  test.log((at += 1), mapEffect("00200010"));
  expect(test.log((at += 1), mapEffect("02000100")).alerts).toMatchObject([
    { messageKey: "snakingSwap", values: { role: "healer" } },
  ]);
});

it.each(["16", "0F", "10", "15", "0E", "11", "14", "13", "12"])(
  "accepts snaking slot %s and ignores unrelated effects",
  (slot) => {
    const test = driver();
    test.log(1, mapEffect("00020001", slot));
    expect(test.log(2, mapEffect("08000400", slot)).alerts).toMatchObject([
      { messageKey: "snakingPair" },
    ]);
    expect(test.log(3, mapEffect("00020001", "FF")).alerts).toEqual([]);
    expect(test.log(4, mapEffect("00000000", slot)).alerts).toEqual([]);
    expect(test.log(5, mapEffect("00020001", slot)).alerts).toEqual([]);
  },
);

it.each([
  ["02", "00800040", "N", "stack"],
  ["02", "08000400", "N", "spread"],
  ["04", "00800040", "S", "stack"],
  ["04", "08000400", "S", "spread"],
] as const)("calls Deep Varial for slot %s / flags %s", (slot, flags, direction, mechanic) => {
  const result = driver().log(100, mapEffect(flags, slot));
  expect(result.alerts).toMatchObject([
    { messageKey: "deepVarial", severity: "info", values: { direction, mechanic } },
  ]);
  expect(result.contentFailures).toEqual([]);
});
