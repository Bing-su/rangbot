import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-dungeon-the-underkeep");
if (entry === undefined) {
  throw new Error("Missing Underkeep registration");
}
const registration = entry;

const mapEffect = (location: string) => `257 101:800375A9:00020001:${location}:00:0000`;
const vanishingClone = { id: "40000001", name: "Soldier S0" };
const cleavingClone = "40000002";
const tether = `Tether 23:${vanishingClone.id}:Soldier S0:${cleavingClone}:Soldier S0:0000:0000:0147:0000:0000:0000`;

it.each([
  ["1433", "gargant", "almighty-racket-10196", 4600],
  ["1435", "soldier", "thunderous-slash-20193", 4300],
  ["1436", "valia", "coordinate-march-30213", 6300],
])("recovers arena %s at the seal and stops on unseal", (seal, boss, row, remainingMs) => {
  const run = encounterDriver(registration, "the-underkeep");
  run.next(combatInput.zone(1, 0, "4F2"));
  const recovered = run.log(16000, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`);
  expect(recovered.structured?.frame.phaseId).toBe(boss + "/arena");
  expect(run.upcoming().find(({ id }) => id.endsWith("/" + row))?.remainingMs).toBe(remainingMs);
  run.log(17000, "SystemLogMessage 29:80000001:7DE:0:0:0");
  expect(run.upcoming()).toEqual([]);
});

it("uses the two distinct turret locations received before the 500 ms deadline", () => {
  const run = encounterDriver(registration, "the-underkeep");
  run.next(combatInput.zone(1, 0, "4F2"));
  run.log(1000, mapEffect("21"));
  run.log(1100, combatInput.cast("A64C", vanishingClone));
  run.log(1200, mapEffect("21"));
  run.log(1300, mapEffect("23"));
  expect(run.tick(1599).alerts).toEqual([]);
  expect(run.tick(1600).alerts).toMatchObject([
    { messageKey: "spreadQuadrant", values: { direction: "SW" }, dueMs: 1600 },
  ]);
  run.log(2000, combatInput.cast("A64C", vanishingClone));
  expect(run.tick(2500).alerts).toMatchObject([{ messageKey: "global.spread", dueMs: 2500 }]);
});

it.each([
  ["A89B", "E"],
  ["A89C", "W"],
])("looks up only the tethered clone for Sector Bisector %s", (skill, direction) => {
  const run = encounterDriver(registration, "the-underkeep");
  run.next(combatInput.zone(1, 0, "4F2"));
  run.log(1000, tether);
  const pending = run.log(1100, combatInput.action(skill, vanishingClone));
  expect(pending.alerts).toEqual([]);
  const request = run.request(pending);
  expect(request).toMatchObject({ actorIds: [cleavingClone], required: ["heading"] });
  const reply = run.reply(1200, request, {
    kind: "positions",
    positions: [{ actorId: cleavingClone, sampledAtMs: 1150, x: 100, y: 100, heading: Math.PI }],
  });
  expect(reply.alerts).toMatchObject([{ messageKey: "safeHalf", values: { direction } }]);
  const repeatedWithoutTether = run.log(9200, combatInput.action(skill, vanishingClone));
  expect(repeatedWithoutTether.alerts).toEqual([]);
  expect(repeatedWithoutTether.positionRequests).toEqual([]);
});

it.each([
  [
    "en",
    "Valia Pira",
    ["19", "10", "0E"],
    "laser",
    "Inner Southeast => Inner Northeast (after wall laser)",
  ],
  ["ko", "발리아 피라", ["18", "11", "16"], "orb", "안쪽 북동쪽 => 안쪽 남동쪽 (구슬 폭발 이후)"],
])(
  "localizes the march route and moves only on the selected %s resolution",
  async (language, name, orbs, move, expected) => {
    const run = encounterDriver(registration, "the-underkeep", language);
    run.next(combatInput.zone(1, 0, "4F2"));
    const boss = { id: "40000001", name };
    run.log(1000, combatInput.cast("A611", boss));
    for (const [index, orb] of orbs.entries()) {
      run.log(1100 + index, mapEffect(orb));
    }
    const duplicate = orbs[0];
    if (duplicate !== undefined) {
      run.log(1200, mapEffect(duplicate));
    }
    expect(run.tick(1499).alerts).toEqual([]);
    const warning = run.tick(1500).alerts[0];
    expect(warning).toMatchObject({
      messageKey: "marchRouteThenMove",
      dueMs: 1500,
      durationMs: 9000,
    });
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(
      content.translate(i18n, "marchRouteThenMove", { values: warning?.values }),
    ).toMatchObject({ text: expected });
    const laser = combatInput.action("A87A", {
      id: "40000002",
      name: language === "ko" ? "발리아 포탑" : "Coordinate Turret",
    });
    const orb = combatInput.action("A6F1", {
      id: "40000003",
      name: language === "ko" ? "발리아 비트" : "Coordinate Bit",
    });
    const selected = move === "laser" ? laser : orb;
    expect(run.log(1600, move === "laser" ? orb : laser).alerts).toEqual([]);
    expect(run.log(1700, selected).alerts).toMatchObject([
      { messageKey: "global.move", dueMs: 1700 },
    ]);
    expect(run.log(1800, selected).alerts).toEqual([]);
  },
);

it("clears an obsolete move cue when a subsequent march has an unknown pattern", () => {
  const run = encounterDriver(registration, "the-underkeep");
  run.next(combatInput.zone(1, 0, "4F2"));
  const march = combatInput.cast("A611", { id: "40000001", name: "Valia Pira" });
  run.log(1000, mapEffect("0E"));
  run.log(1000, mapEffect("10"));
  run.log(1000, mapEffect("19"));
  run.log(1100, march);
  expect(run.tick(1600).alerts).toMatchObject([{ messageKey: "marchRouteThenMove" }]);
  run.log(1700, mapEffect("0D"));
  run.log(1800, mapEffect("10"));
  run.log(1900, march);
  expect(run.tick(2400).alerts).toMatchObject([{ messageKey: "global.dirUnknown" }]);
  expect(
    run.log(2500, combatInput.action("A87A", { id: "40000002", name: "Coordinate Turret" })).alerts,
  ).toEqual([]);
});

it("uses a fresh observed heading for Sector Bisector without a query", () => {
  const run = encounterDriver(registration, "the-underkeep");
  run.next(combatInput.zone(1, 0, "4F2"));
  run.log(900, "261 105:Add:40000002:PosX:100:PosY:100:PosZ:0:Heading:3.14159");
  run.log(1000, tether);
  const aoe = combatInput.action("A89B", vanishingClone).replace(/^21\|/, "22|");
  const hit = run.log(1100, aoe);
  expect(hit.positionRequests).toEqual([]);
  expect(hit.alerts).toMatchObject([
    { messageKey: "safeHalf", values: { direction: "E" }, dueMs: 1100 },
  ]);
});

it.each([
  ["16,1A", "SE", "NE", undefined],
  ["0E,17", "NW", "NE", undefined],
  ["15,16", "NW", "NE", undefined],
  ["13,15", "SW", "NW", undefined],
  ["12,14,15", "SE", "NE", "orb"],
  ["0D,1A,1C", "NE", "SE", "laser"],
])("recognizes the observed march route %s", (locations, first, second, move) => {
  const run = encounterDriver(registration, "the-underkeep");
  run.next(combatInput.zone(1, 0, "4F2"));
  for (const location of locations.split(",")) {
    run.log(1000, mapEffect(location));
  }
  run.log(1100, combatInput.cast("A611", { id: "40000001", name: "Valia Pira" }));
  const alerts = run.tick(1600).alerts;
  expect(alerts).toMatchObject([
    {
      messageKey: move === undefined ? "marchRoute" : "marchRouteThenMove",
      dueMs: 1600,
      values: move === undefined ? { first, second } : { first, second, move },
    },
  ]);
});
