import {
  action,
  cast,
  driver,
  extraCast,
  mapEffect,
  marker,
  position,
  tether,
  wipe,
} from "$project/tests/helpers/r11s";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const portals = [
  { x: 131, y: 85, stretch: "SW", destination: "west" },
  { x: 131, y: 115, stretch: "NW", destination: "west" },
  { x: 69, y: 85, stretch: "SE", destination: "east" },
  { x: 69, y: 115, stretch: "NE", destination: "east" },
] as const;

function collect(test: ReturnType<typeof driver>, personal: boolean) {
  test.log(300, tether("40000010", personal ? "10FF0001" : "10FF0005"));
  for (let index = 2; index <= 4; index += 1) {
    test.log(300 + index, tether(`4000001${index}`, `10FF000${index}`));
  }
}

it.each(portals)(
  "stretches from portal $x/$y and chooses a tower using current platform",
  ({ x, y, stretch, destination }) => {
    for (const playerX of [70, 130]) {
      const test = driver();
      test.log(100, cast("B43F"));
      test.log(200, position("40000010", x, y));
      collect(test, true);
      expect(test.tick(400).alerts).toMatchObject([
        { messageKey: "tetherDirectionLater", values: { direction: stretch } },
      ]);
      test.log(1000, cast("B444", 10));
      expect(test.tick(4999).positionRequests).toEqual([]);
      expect(test.tick(5000).positionRequests).toMatchObject([{ actorIds: ["10FF0001"] }]);
      const same = (playerX < 100 ? "west" : "east") === destination;
      const across = destination === "east" ? "eastTowers" : "westTowers";
      expect(test.reply(5001, playerX).alerts).toMatchObject([
        { messageKey: same ? "sameTowers" : across, durationMs: 6000 },
      ]);
    }
  },
);

it.each([
  { location: "16", playerX: 70, position: "Front" },
  { location: "16", playerX: 130, position: "Back" },
  { location: "17", playerX: 70, position: "Back" },
  { location: "17", playerX: 130, position: "Front" },
])(
  "guides fire breath and tether puddles to $position at $playerX for map $location",
  ({ location, playerX, position: expectedPosition }) => {
    for (const personal of [false, true]) {
      const test = driver();
      test.log(100, cast("B43F"));
      test.log(200, position("40000010", 131, 85));
      collect(test, personal);
      test.tick(400);
      test.log(500, mapEffect(location));
      test.log(1000, marker("00F4", personal ? "10FF0005" : "10FF0001"));
      const key = personal ? "tetherPuddles" : "fireBreath";
      expect(test.reply(1001, playerX).alerts).toMatchObject([
        { messageKey: `${key}${expectedPosition}`, durationMs: 6000 },
      ]);
    }
  },
);

it("calls bait later for the four untethered players, then uses same-platform towers", () => {
  const test = driver();
  test.log(100, cast("B43F"));
  collect(test, false);
  expect(test.tick(404).alerts).toMatchObject([
    { messageKey: "fireBreathLater", severity: "info" },
  ]);
  expect(test.log(500, tether()).alerts).toEqual([]);
  test.log(1000, cast("B444", 10));
  expect(test.tick(4999).alerts).toEqual([]);
  const towers = test.tick(5000);
  expect(towers.positionRequests).toEqual([]);
  expect(towers.alerts).toMatchObject([
    { messageKey: "baitTowers", dueMs: 5000, durationMs: 6000 },
  ]);
  expect(test.tick(6000).alerts).toEqual([]);
});

it.each([
  [70, "sameTowers"],
  [130, "westTowers"],
] as const)(
  "guides a confirmed personal tether with only one recipient at x=%s",
  (playerX, messageKey) => {
    const test = driver();
    test.log(100, cast("B43F"));
    test.log(200, position("40000010", 131, 85));
    test.log(300, tether());
    test.tick(400);
    test.log(1000, cast("B444", 10));
    test.tick(5000);
    expect(test.reply(5001, playerX).alerts).toMatchObject([{ messageKey, durationMs: 6000 }]);
  },
);

it("does not infer an untethered assignment from an incomplete recipient list", () => {
  const test = driver();
  test.log(100, cast("B43F"));
  test.log(300, tether("40000010", "10FF0002"));
  test.tick(400);
  test.log(1000, cast("B444", 10));
  const towers = test.tick(5000);
  expect(towers.positionRequests).toEqual([]);
  expect(towers.alerts).toMatchObject([{ messageKey: "knockbackTowers", dueMs: 5000 }]);
});

it("falls back without inventing a platform or Meteorain pattern", () => {
  const test = driver();
  test.log(100, cast("B43F"));
  collect(test, true);
  expect(test.tick(400).alerts).toMatchObject([{ messageKey: "tetherLater" }]);
  test.log(500, cast("B444", 10));
  const towers = test.tick(4500);
  expect(towers.positionRequests).toEqual([]);
  expect(towers.alerts).toMatchObject([{ messageKey: "knockbackTowers", dueMs: 4500 }]);
  test.log(5000, marker("00F4", "10FF0005"));
  expect(test.reply(5001, 70).alerts).toMatchObject([{ messageKey: "tetherPuddlesFallback" }]);
  const breath = driver();
  breath.log(100, cast("B43F"));
  breath.log(200, marker("00F4"));
  expect(breath.reply(201).alerts).toMatchObject([{ messageKey: "fireBreathFallback" }]);
});

it("falls back when a personal tower assignment needs an unavailable platform query", () => {
  const test = driver();
  test.log(100, cast("B43F"));
  test.log(200, position("40000010", 131, 85));
  collect(test, true);
  test.tick(400);
  test.log(1000, cast("B444", 10));
  expect(test.tick(5000).positionRequests).toMatchObject([{ actorIds: ["10FF0001"] }]);
  expect(test.reply(5001).alerts).toMatchObject([{ messageKey: "knockbackTowers" }]);
});

it("resets the first tether set once and accepts the second set", () => {
  const test = driver();
  test.log(100, cast("B43F"));
  test.log(200, position("40000010", 131, 85));
  test.log(300, tether());
  test.tick(400);
  test.log(500, action("B442"));
  test.log(600, position("40000010", 69, 115));
  test.log(700, tether());
  expect(test.tick(800).alerts).toMatchObject([{ values: { direction: "NE" } }]);
  test.log(900, action("B442"));
  expect(test.log(1000, tether()).alerts).toEqual([]);
});

it("drops queries on source loss and does not reuse them after reset", () => {
  const test = driver();
  test.log(100, cast("B43F"));
  test.log(200, marker("00F4"));
  expect(test.next({ kind: "sourceLost", elapsedMs: 300 }).positionRequests).toEqual([]);
  test.log(400, wipe);
  expect(test.tick(2000).alerts).toEqual([]);
});

it("computes domination safe spots once from orthogonal explosions", () => {
  const test = driver();
  test.log(100, extraCast("B7BC", 80, 100, 0));
  test.log(200, extraCast("B7BC", 100, 80, Math.PI / 2));
  expect(test.log(300, extraCast("B7BC", 100, 120, Math.PI / 2)).alerts).toMatchObject([
    { messageKey: "danceNorthSouth", values: { direction: "E" } },
  ]);
  expect(test.log(400, extraCast("B7BC", 120, 100, 0)).alerts).toEqual([]);
});
