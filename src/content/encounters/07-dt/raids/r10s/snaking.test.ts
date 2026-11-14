import {
  action,
  cast,
  driver,
  mapEffect,
  red,
  registration,
  wipe,
} from "$project/tests/helpers/r10s";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

function openingDriver() {
  const test = driver();
  test.log(0, "260 104:1:0:1:1");
  test.log(0, "260 104:1:1:1:1");
  return test;
}

it.each(["cast", "action"])("establishes the opening with a %s before any flags", (kind) => {
  const test = driver();
  test.log(100, kind === "cast" ? cast("B5D9") : action("B5D9", red));
  for (let round = 1; round <= 5; round += 1) {
    test.log(round * 1000, mapEffect("00200010"));
    test.log(round * 1000 + 1, action("B5D9", red));
    const frame = test.log(round * 1000 + 2, mapEffect("02000100"));
    expect(frame.alerts).toMatchObject([
      { messageKey: round <= 4 ? "snakingPair" : "snakingSwap" },
    ]);
  }
});

it.each([
  ["en", "Water: Stack/Fire: Protean (Swap order unknown)"],
  ["ko", "물: 모이기/불: 8방향 산개 (교대 순서 알 수 없음)"],
])(
  "keeps observed mechanics but no invented swap order in %s on a cut start",
  async (language, text) => {
    const test = driver();
    test.log(0, "260 104:1:1:1:1");
    const locale = await content.createI18n(language, registration.catalogs);
    for (let round = 1; round <= 6; round += 1) {
      test.log(round * 1000, mapEffect("00200010"));
      test.log(round * 1000 + 1, action("B5D9", red));
      const alert = test.log(round * 1000 + 2, mapEffect("02000100")).alerts[0];
      if (alert === undefined) {
        throw new Error("Missing observed Snaking mechanics");
      }
      expect(alert).toMatchObject({
        messageKey: "snakingPairUnknown",
        durationMs: 6000,
        dueMs: round * 1000 + 2,
      });
      expect(content.translate(locale, alert.messageKey, { values: alert.values })).toMatchObject({
        text,
      });
    }
  },
);

it("drops the old opening and pending element on wipe", () => {
  const test = openingDriver();
  test.log(100, mapEffect("00200010"));
  test.log(200, wipe);
  expect(test.log(300, mapEffect("02000100")).alerts).toEqual([]);
  expect(test.log(400, mapEffect("00200010")).alerts).toMatchObject([
    { messageKey: "snakingPairUnknown" },
  ]);
});

it.each(["B381", "B5AE"])(
  "does not assume an opening after phase %s even with a known pull",
  (phase) => {
    const test = openingDriver();
    test.log(50, action("B5D9", red));
    test.log(100, action(phase, red));
    test.log(200, action("B5D9", red));
    test.log(300, mapEffect("00200010"));
    expect(test.log(400, mapEffect("02000100")).alerts).toMatchObject([
      { messageKey: "snakingPairUnknown" },
    ]);
  },
);

it.each([
  ["00200010", "00020001", "08000400"],
  ["02000100", "08000400", "00020001"],
])("does not pair two observations of the same element: %s then %s", (first, repeated, other) => {
  const test = openingDriver();
  test.log(100, mapEffect(first));
  expect(test.log(200, mapEffect(repeated)).alerts).toEqual([]);
  expect(test.log(300, mapEffect(other)).alerts).toMatchObject([
    {
      messageKey: "snakingPairUnknown",
      values: {
        firstElement: "water",
        firstMechanic: "protean",
        secondElement: "fire",
        secondMechanic: "stack",
      },
    },
  ]);
});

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
        const test = openingDriver();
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
  const test = openingDriver();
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
  const test = openingDriver();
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
    const test = openingDriver();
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
