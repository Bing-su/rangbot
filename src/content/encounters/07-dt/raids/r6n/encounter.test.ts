import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-raid-r6n");
if (entry === undefined) {
  throw new Error("Missing R6N");
}
const registration = entry;
const playerId = "10FF0001";

function driver() {
  const run = encounterDriver(registration, "r6n", "ko");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4EA" });
  run.next({ kind: "playerSnapshot", elapsedMs: 0, playerId, playerName: "Player", job: 24 });
  return run;
}
const cast = (id: string) => combatInput.cast(id, { id: "40000001", name: "슈거 라이엇" });
const marker = (id: string, target: string) =>
  `TargetIcon 1B:${target}:Player:0000:0000:${id}:0000:0000:0000`;

it("discards an incomplete Color Riot pair on wipe", () => {
  const run = driver();
  expect(run.log(100, marker("0156", playerId)).alerts).toEqual([]);
  run.log(200, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.log(300, marker("0156", "10FF0002")).alerts).toEqual([]);
  expect(run.log(400, marker("0156", "10FF0003")).alerts).toMatchObject([
    { messageKey: "global.avoidTankCleave", severity: "info", dueMs: 400 },
  ]);
});

it.each([
  ["A66F", "global.aoe"],
  ["A675", "global.spread"],
  ["A65B", "waterStacks"],
  ["A65C", "waterStacks"],
  ["A65E", "landSpread"],
])("warns on %s at receipt with the Korean source name", (id, messageKey) => {
  expect(driver().log(100, cast(id)).alerts).toMatchObject([{ messageKey, dueMs: 100 }]);
});

it("keeps Fire and Thunder suppression separate and ignores the upstream unmatched Thunder ID", () => {
  const run = driver();
  expect(run.log(100, cast("A65B")).alerts).toMatchObject([{ messageKey: "waterStacks" }]);
  expect(run.log(200, cast("A65C")).alerts).toEqual([]);
  expect(run.log(300, cast("A65D")).alerts).toEqual([]);
  expect(run.log(400, cast("A65E")).alerts).toMatchObject([{ messageKey: "landSpread" }]);
  expect(run.log(5100, cast("A65C")).alerts).toMatchObject([{ messageKey: "waterStacks" }]);
});

it("uses the Pudding Party target and consumes Color Riot markers in pairs by actor ID", () => {
  const run = driver();
  expect(run.log(100, marker("0131", playerId)).alerts).toMatchObject([
    { messageKey: "global.stackOnYou" },
  ]);
  expect(run.log(200, marker("0156", "10FF0002")).alerts).toEqual([]);
  expect(run.log(300, marker("0156", playerId)).alerts).toMatchObject([
    { messageKey: "global.tankCleaveOnYou", severity: "info" },
  ]);
  expect(run.log(400, marker("0156", "10FF0002")).alerts).toEqual([]);
  expect(run.log(500, marker("0156", "10FF0003")).alerts).toMatchObject([
    { messageKey: "global.avoidTankCleave", severity: "info" },
  ]);
});

it.each([
  ["A65B", "Healer Groups (in water)", "물에서 힐러 그룹 쉐어"],
  ["A65E", "Spread (not in water)", "땅에서 산개"],
])("renders display and speech for %s in both languages", async (id, en, ko) => {
  const [alert] = driver().log(100, cast(id)).alerts;
  if (alert === undefined || alert.speechKey === undefined) {
    throw new Error("Missing river instruction");
  }
  const locale = await content.createI18n("en", registration.catalogs);
  for (const [language, expected] of [
    ["en", en],
    ["ko", ko],
  ] as const) {
    expect(content.translate(locale, alert.messageKey, { language }).text).toBe(expected);
    expect(content.translate(locale, alert.speechKey, { language }).text).toBe(expected);
  }
});
