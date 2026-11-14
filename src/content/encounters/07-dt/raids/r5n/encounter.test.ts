import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-raid-r5n");
if (entry === undefined) {
  throw new Error("Missing R5N");
}
const registration = entry;
const playerId = "10FF0001";
const boss = { id: "40000001", name: "Dancing Green" };
function driver(logLanguage = "en") {
  const run = encounterDriver(registration, "r5n", logLanguage);
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4E8" });
  run.next({ kind: "playerSnapshot", elapsedMs: 0, playerId, playerName: "Player", job: 24 });
  return run;
}
const marker = (id: string) => `TargetIcon 1B:${id}:Same Name:0000:0000:01D7:0000:0000:0000`;

it("discards an incomplete Deep Cut pair on wipe", () => {
  const run = driver();
  expect(run.log(100, marker(playerId)).alerts).toEqual([]);
  run.log(200, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.log(300, marker("10FF0002")).alerts).toEqual([]);
  expect(run.log(400, marker("10FF0003")).alerts).toMatchObject([
    { messageKey: "global.avoidTankCleave", severity: "info", dueMs: 400 },
  ]);
});

it.each([
  ["A6C9", "west"],
  ["A6CA", "east"],
  ["A6FF", "global.stackOnYou"],
  ["A6F9", "global.aoe"],
  ["A6C8", "global.aoe"],
  ["A702", "global.spread"],
])("warns immediately for %s with the localized boss name", (id, messageKey) => {
  const run = driver("ko");
  const cast = combatInput.cast(
    id,
    { ...boss, name: "댄싱 그린" },
    { id: playerId, name: "Player" },
  );
  expect(run.log(100, cast).alerts).toMatchObject([{ messageKey, dueMs: 100 }]);
});

it("suppresses the second Eighth Beats cast only within the shared five-second window", () => {
  const run = driver();
  expect(run.log(100, combatInput.cast("A702", boss)).alerts).toHaveLength(1);
  expect(run.log(200, combatInput.cast("A703", boss)).alerts).toEqual([]);
  expect(run.log(5100, combatInput.cast("A703", boss)).alerts).toMatchObject([
    { messageKey: "global.spread", dueMs: 5100 },
  ]);
});

it("consumes each Deep Cut pair and identifies the local target by actor ID", () => {
  const run = driver();
  expect(run.log(100, marker("10FF0002")).alerts).toEqual([]);
  expect(run.log(200, marker(playerId)).alerts).toMatchObject([
    { messageKey: "global.tankCleaveOnYou", severity: "info", dueMs: 200 },
  ]);
  expect(run.log(300, marker("10FF0002")).alerts).toEqual([]);
  expect(run.log(400, marker("10FF0003")).alerts).toMatchObject([
    { messageKey: "global.avoidTankCleave", severity: "info", dueMs: 400 },
  ]);
});
