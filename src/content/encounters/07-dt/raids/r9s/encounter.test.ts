import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import {
  boss,
  cast,
  driver,
  extraCast,
  gain,
  marker,
  playerId,
  registration,
  wipe,
} from "$project/tests/helpers/r9s";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

it("does not assume personal absence when a pull is observed without player identity", () => {
  const test = encounterDriver(registration, "r9s-no-player");
  test.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "529" });
  test.log(0, "260 104:1:0:1:1");
  test.log(10, "260 104:1:1:1:1");
  expect(test.log(100, cast("B39D")).alerts).toMatchObject([{ messageKey: "stackUnknown" }]);
});

it.each([
  ["en", "B39C", "rolePositionsUnknown", "Check debuff: role positions or avoid"],
  ["ko", "B39C", "rolePositionsUnknown", "디버프 확인: 직업군별 위치 또는 피하기"],
  ["en", "B39D", "stackUnknown", "Check debuff: stack or avoid"],
  ["ko", "B39D", "stackUnknown", "디버프 확인: 모이기 또는 피하기"],
])("keeps %s %s advice conditional on a cut start", async (language, id, messageKey, text) => {
  const test = driver();
  test.log(0, "260 104:1:1:1:1");
  test.log(50, gain("127A", "00", "10FF0002"));
  expect(test.log(100, cast(id)).alerts).toMatchObject([
    { messageKey, speechKey: messageKey, severity: "info", dueMs: 100, durationMs: 3000 },
  ]);
  const locale = await content.createI18n(language, registration.catalogs);
  expect(content.translate(locale, messageKey, { language })).toMatchObject({ text });
});

it.each([
  ["B39C", "rolePositions", "avoidRolePositions"],
  ["B39D", "stack", "avoidStack"],
])(
  "retains %s normal pull behavior and learns a later personal assignment",
  (id, normal, avoid) => {
    const test = driver();
    test.log(0, "260 104:1:0:1:1");
    test.log(10, "260 104:1:1:1:1");
    expect(test.log(100, cast(id)).alerts).toMatchObject([{ messageKey: normal }]);
    test.log(200, gain("127A"));
    expect(test.log(300, cast(id)).alerts).toMatchObject([{ messageKey: avoid }]);
    expect(test.log(13200, cast(id)).alerts).toMatchObject([{ messageKey: normal }]);
  },
);

it("replaces uncertain advice with observed personal avoidance and then the source cutoff", () => {
  const test = driver();
  expect(test.log(100, cast("B39D")).alerts).toMatchObject([{ messageKey: "stackUnknown" }]);
  test.log(200, gain("127A"));
  expect(test.log(300, cast("B39D")).alerts).toMatchObject([{ messageKey: "avoidStack" }]);
  expect(test.log(13200, cast("B39D")).alerts).toMatchObject([{ messageKey: "stack" }]);
});

it("does not suppress distinct or repeated casts sharing a raidwide rule", () => {
  const test = driver();
  const ids = ["B384", "B340", "B384", "B333", "B33E", "B344", "B341", "B333"];
  for (const [index, id] of ids.entries()) {
    expect(test.log(100 + index, cast(id)).alerts).toMatchObject([
      { messageKey: index < 3 ? "global.aoe" : "global.bigAoe", dueMs: 100 + index },
    ]);
  }
});

it.each([
  ["B384", "global.aoe", "info"],
  ["B34A", "global.getOut", "alert"],
  ["B333", "global.bigAoe", "info"],
  ["B33E", "global.bigAoe", "info"],
  ["B344", "global.bigAoe", "info"],
  ["B340", "global.aoe", "info"],
  ["B341", "global.bigAoe", "info"],
  ["B3A0", "global.getTowers", "alert"],
] as const)("preserves %s severity, text and duration", (id, messageKey, severity) => {
  const result = driver().log(100, cast(id));
  expect(result.alerts).toMatchObject([
    { messageKey, severity, durationMs: 3000, speechKey: messageKey },
  ]);
  expect(result.contentFailures).toEqual([]);
  expect(driver().log(100, cast(id, { ...boss, name: "Unrelated" })).alerts).toEqual([]);
});

it.each([0, 7, 8, 9, 10])("uses Satisfied count %s for the personal tank cleave", (count) => {
  const test = driver();
  test.log(100, gain("1277", count.toString(16).toUpperCase().padStart(2, "0"), boss.id));
  expect(test.log(200, marker("01D4")).alerts).toMatchObject([
    { messageKey: count >= 8 ? "bigTankCleave" : "global.tankCleaveOnYou", severity: "alert" },
  ]);
  expect(test.log(300, marker("01D4", "10FF0002")).alerts).toEqual([]);
  test.log(400, wipe);
  expect(test.log(500, marker("01D4")).alerts).toMatchObject([
    { messageKey: "global.tankCleaveOnYou" },
  ]);
});

it.each([
  [playerId, "Player", "global.stackOnYou"],
  ["10FF0002", "Other Player", "global.stackOnPlayer"],
  ["E0000000", "", "global.stackMarker"],
] as const)("supports the stack headmarker without source evidence: %s", (id, name, messageKey) => {
  expect(driver().log(100, marker("0131", id, name)).alerts).toMatchObject([
    { messageKey, severity: "alert" },
  ]);
});

it("announces Aetherletting only for the local player", () => {
  expect(driver().log(100, marker("028C")).alerts).toMatchObject([
    { messageKey: "aetherlettingOnYou", severity: "info" },
  ]);
  expect(driver().log(100, marker("028C", "10FF0002")).alerts).toEqual([]);
});

it.each([
  ["B39C", "rolePositions", "avoidRolePositions"],
  ["B39D", "stack", "avoidStack"],
])(
  "switches %s at the exact early Hell Awaits expiry, independently of the loss line",
  (id, normal, avoid) => {
    const test = driver();
    test.log(100, gain("127A"));
    expect(test.log(200, cast(id)).alerts).toMatchObject([{ messageKey: avoid, severity: "info" }]);
    expect(test.log(13099, cast(id)).alerts).toMatchObject([{ messageKey: avoid }]);
    test.tick(13100);
    expect(test.log(13101, cast(id)).alerts).toMatchObject([{ messageKey: normal }]);
    const other = driver();
    other.log(100, gain("127A", "00", "10FF0002"));
    expect(other.log(200, cast(id)).alerts).toMatchObject([{ messageKey: `${normal}Unknown` }]);
  },
);

it("clears the Hell Awaits cutoff and the collected first flail on wipe", () => {
  const test = driver();
  test.log(100, gain("127A"));
  test.log(200, extraCast("B38B", 90, 95));
  test.log(300, wipe);
  expect(test.log(350, cast("B39D")).alerts).toMatchObject([{ messageKey: "stackUnknown" }]);
  test.log(400, gain("127A"));
  expect(test.log(500, extraCast("B38B", 110, 120)).alerts).toEqual([]);
  test.tick(13100);
  expect(test.log(13101, cast("B39D")).alerts).toMatchObject([{ messageKey: "avoidStack" }]);
});

it.each([
  ["B39C", "rolePositions", "avoidRolePositions"],
  ["B39D", "stack", "avoidStack"],
])(
  "keeps the latest personal Hell Awaits cutoff for %s without requiring a tick",
  (id, normal, avoid) => {
    const test = driver();
    test.log(100, gain("127A"));
    test.log(1000, gain("127A"));
    expect(test.log(13100, cast(id)).alerts).toMatchObject([{ messageKey: avoid, dueMs: 13100 }]);
    expect(test.log(13999, cast(id)).alerts).toMatchObject([{ messageKey: avoid }]);
    expect(test.log(14000, cast(id)).alerts).toMatchObject([{ messageKey: normal, dueMs: 14000 }]);
  },
);

it.each([
  [95, 120, "near", "far"],
  [80, 105, "far", "near"],
  [90, 110, "far", "far"],
])("measures each flail independently at y=%s/%s", (firstY, secondY, distance1, distance2) => {
  const test = driver();
  expect(test.log(100, extraCast("B38B", 90, firstY)).alerts).toEqual([]);
  expect(test.log(101, extraCast("B38B", 110, secondY)).alerts).toMatchObject([
    {
      messageKey: "flails",
      severity: "info",
      values: { distance1, distance2, first: "NW", second: "SE" },
    },
  ]);
  expect(test.log(200, extraCast("B38B", 90, firstY)).alerts).toEqual([]);
});

it("matches the Korean boss independently of the display locale", () => {
  expect(
    driver(24, "ko").log(100, cast("B384", { ...boss, name: "뱀프 파탈" })).alerts,
  ).toMatchObject([{ messageKey: "global.aoe" }]);
});

it.each(["en", "ko"] as const)("resolves every compound callout in %s", async (language) => {
  const locale = await content.createI18n(language, registration.catalogs);
  for (const alert of [
    { messageKey: "halfMoonBig", values: { first: "right", second: "left" } },
    {
      messageKey: "halfMoonCombinedBig",
      values: { first: "W", second: "E", coffin1: "inside", coffin2: "outside" },
    },
    { messageKey: "batsInner", values: { first: "NNE", second: "unknown" } },
    { messageKey: "batsMiddle", values: { first: "N", second: "SE", third: "NNW" } },
    {
      messageKey: "flails",
      values: { first: "NW", second: "SE", distance1: "near", distance2: "far" },
    },
  ]) {
    const translated = content.translate(locale, alert.messageKey, {
      language,
      values: alert.values,
    });
    expect(translated.kind).toBe("translated");
    expect(translated.text).not.toMatch(/\{\{|\$t\(/);
  }
});

it("reports a centered flail as unknown without inventing an arena quadrant", () => {
  const test = driver();
  test.log(100, extraCast("B38B", 100, 100));
  expect(test.log(101, extraCast("B38B", 90, 80)).alerts).toMatchObject([
    {
      messageKey: "flails",
      values: { first: "unknown", second: "NW", distance1: "near", distance2: "far" },
    },
  ]);
});

it.each([
  ["en", "NNE", "ENE", "ESE", "SSE", "SSW", "WSW", "WNW", "NNW"],
  ["ko", "1시", "2시", "4시", "5시", "7시", "8시", "10시", "11시"],
] as const)("preserves all intermediate bat sector labels in %s", async (language, ...expected) => {
  const locale = await content.createI18n(language, registration.catalogs);
  const sectors = ["NNE", "ENE", "ESE", "SSE", "SSW", "WSW", "WNW", "NNW"];
  expect(
    sectors.map((direction) => content.translate(locale, `batDir${direction}`, { language }).text),
  ).toEqual(expected);
});
