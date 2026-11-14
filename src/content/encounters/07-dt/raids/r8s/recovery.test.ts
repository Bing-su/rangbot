import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const entry = registry.find(({ id }) => id === "dt-raid-r8s");
if (entry === undefined) {
  throw new Error("Missing R8S registration");
}
const registration = entry;

function driver(language: string) {
  const run = encounterDriver(registration, "r8s-recovery", language);
  const boss = { id: "40000001", name: language === "en" ? "Howling Blade" : "하울링 블레이드" };
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4EF" });
  return { run, boss };
}

it.each([
  ["en", "big AoE!"],
  ["ko", "강한 전체 공격!"],
])("recovers Ravenous Saber and its subsequent %s warning", async (language, text) => {
  const { run, boss } = driver(language);
  run.log(1000, "257 101:800375A9:00080004:01:F3:0000");
  expect(run.upcoming().find((row) => row.id.endsWith("/ravenous-saber-1-3568"))?.remainingMs).toBe(
    13000,
  );
  expect(run.log(2000, combatInput.cast("A749", boss)).alerts).toMatchObject([
    {
      messageKey: "global.bigAoe",
      speechKey: "global.bigAoe",
      severity: "info",
      dueMs: 2000,
      durationMs: 7000,
    },
  ]);
  const i18n = await content.createI18n(language, registration.catalogs);
  expect(content.translate(i18n, "global.bigAoe", { language }).text).toBe(text);
  run.log(3000, "Director 21:80034E6C:4000000F:4EF:00:00:00");
  expect(run.upcoming()).toEqual([]);
  expect(run.failures).toEqual([]);
});

it.each([
  ["en", "Light Party Platform"],
  ["ko", "4:4 그룹별 플랫폼"],
])("recovers phase two and its timed %s platform warning", async (language, text) => {
  const { run, boss } = driver(language);
  run.log(1000, combatInput.action("A82D", boss));
  expect(run.upcoming().find((row) => row.id.endsWith("/quake-iii-6623"))?.remainingMs).toBe(56300);
  expect(run.tick(50299).alerts).toEqual([]);
  expect(run.tick(50300).alerts).toMatchObject([
    { messageKey: "platform", speechKey: "platform", dueMs: 50300, severity: "info" },
  ]);
  const i18n = await content.createI18n(language, registration.catalogs);
  expect(content.translate(i18n, "platform", { language }).text).toBe(text);
  expect(run.log(60000, combatInput.cast("A45A", boss)).alerts).toMatchObject([
    { messageKey: "global.healerGroups", dueMs: 60000, severity: "alert" },
  ]);
  run.log(61000, "Director 21:80034E6C:4000000F:4EF:00:00:00");
  expect(run.upcoming()).toEqual([]);
  expect(run.tick(100000).alerts).toEqual([]);
  expect(run.failures).toEqual([]);
});
