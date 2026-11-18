import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-dungeon-origenics");
if (entry === undefined) {
  throw new Error("Missing Origenics registration");
}
const registration = entry;
const herpekaris = { id: "40000001", name: "Herpekaris" };
const deceiver = { id: "40000002", name: "Deceiver" };
const ambrose = { id: "40000003", name: "Ambrose the Undeparted" };
const turret = (id: string, x: number, y: number) => `263 107:${id}:8E4A:${x}:${y}:0:0`;
const cage = (id: string, name: string, y: string) =>
  `StartsCasting 14:${id}:${name}:8E4C:Cage:E0000000::5.00:100:${y}:0:0`;

it.each([
  ["139C", "herpekaris", "north-10173", 2300],
  ["13A0", "deceiver", "center-20183", 3300],
  ["13A2", "ambrose", "center-30173", 2300],
])("recovers arena %s on the seal and closes on unseal", (seal, boss, row, remainingMs) => {
  const run = encounterDriver(registration, "origenics");
  run.next(combatInput.zone(1, 0, "4B8"));
  const recovered = run.log(16000, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`);
  expect(recovered.structured?.frame.phaseId).toBe(boss + "/arena");
  expect(run.upcoming().find(({ id }) => id.endsWith("/" + row))?.remainingMs).toBe(remainingMs);
  run.log(17000, "SystemLogMessage 29:80000001:7DE:0:0:0");
  expect(run.upcoming()).toEqual([]);
});

it("retains the first sweep, complete sequence, and 7.1-second follow-up", () => {
  const run = encounterDriver(registration, "origenics");
  run.next(combatInput.zone(1, 0, "4B8"));
  const first = combatInput.action("8E71", herpekaris).replace(/^21\|/, "22|");
  expect(run.log(1000, first).alerts).toMatchObject([
    { messageKey: "sideAvoidFront", dueMs: 1000, durationMs: 7000, values: { side: "left" } },
  ]);
  run.log(1100, combatInput.cast("8E71", herpekaris));
  run.log(1150, combatInput.cast("8E71", herpekaris));
  run.log(1200, combatInput.cast("8E73", herpekaris));
  expect(run.log(1300, combatInput.cast("8E72", herpekaris)).alerts).toMatchObject([
    {
      messageKey: "sweepSequence",
      values: { first: "left", second: "frontOrSides", third: "right" },
    },
  ]);
  expect(run.tick(8099).alerts).toEqual([]);
  expect(run.tick(8100).alerts).toMatchObject([
    { messageKey: "sideAvoidRear", dueMs: 8100, durationMs: 4500, values: { side: "right" } },
  ]);
  run.log(14000, combatInput.cast("8EA7", herpekaris));
  run.log(15000, first);
  expect(run.tick(22100).alerts).toMatchObject([{ messageKey: "watchRemainingSweeps" }]);
});

it("uses distinct flickering turret rows and only calls Surge direction with north evidence", () => {
  const run = encounterDriver(registration, "origenics");
  run.next(combatInput.zone(1, 0, "4B8"));
  run.log(1000, turret("40000010", -180, -157));
  run.log(1100, turret("40000011", -180, -147));
  run.log(1200, turret("40000011", -180, -147));
  expect(run.log(1300, combatInput.action("8E4A", deceiver)).alerts).toMatchObject([
    { messageKey: "middleNorthLane", values: { side: "west" } },
  ]);
  const surge = combatInput.cast("8E0F", deceiver);
  expect(run.log(2000, surge).alerts).toMatchObject([{ messageKey: "knockbackIntoRealTurret" }]);
  expect(run.tick(4499).alerts).toEqual([]);
  expect(run.tick(4500).alerts).toMatchObject([
    { messageKey: "northLaneKnockbackRight", dueMs: 4500, durationMs: 6000 },
  ]);
  run.log(6000, combatInput.action("8E0F", deceiver));
  run.log(7000, surge);
  expect(run.tick(9500).alerts).toEqual([]);
});

it.each([
  ["en", "Ambrose The Undeparted", "North => Spread"],
  ["ko", "실험체 앰브로즈", "북쪽 => 산개"],
])("calls the first cage lane and later spread in %s", async (language, name, expected) => {
  const run = encounterDriver(registration, "origenics", language);
  run.next(combatInput.zone(1, 0, "4B8"));
  run.log(1000, cage("40000010", name, ""));
  expect(run.log(1100, cage("40000011", name, "-13")).alerts).toEqual([]);
  expect(run.log(1200, cage("40000012", name, "13")).alerts).toMatchObject([
    { messageKey: "lane.middle" },
  ]);
  expect(run.log(1300, cage("40000012", name, "13")).alerts).toEqual([]);
  run.log(5000, combatInput.action("8E4C", { ...ambrose, name }));
  run.log(6000, cage("40000013", name, "0"));
  const warning = run.log(6100, cage("40000014", name, "13")).alerts[0];
  expect(warning).toMatchObject({ messageKey: "cagesThenSpread", values: { safe: "north" } });
  const i18n = await content.createI18n(language, registration.catalogs);
  expect(content.translate(i18n, "cagesThenSpread", { values: warning?.values })).toMatchObject({
    text: expected,
  });
});

it("keeps Electrolance and its first rush on separate delay schedules", () => {
  const run = encounterDriver(registration, "origenics");
  run.next(combatInput.zone(1, 0, "4B8"));
  const rush = combatInput.action("982A", { id: "40000004", name: "Electrolance" });
  run.log(1000, combatInput.action("8E4D", ambrose));
  run.log(1700, rush);
  run.log(1900, rush);
  expect(run.tick(5999).alerts).toEqual([]);
  expect(run.tick(6000).alerts).toMatchObject([
    { messageKey: "avoidZigzag", dueMs: 6000, durationMs: 8000 },
  ]);
  expect(run.tick(6200).alerts).toMatchObject([{ messageKey: "global.sides", dueMs: 6200 }]);
  expect(run.tick(6400).alerts).toEqual([]);
});
