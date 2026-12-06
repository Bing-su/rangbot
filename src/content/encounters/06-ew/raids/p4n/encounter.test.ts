import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Hesperos" };
const entry = registry.find(({ id }) => id === "ew-raid-p4n");
if (entry === undefined) {
  throw new Error("P4N is missing from the content registry");
}
const registration = entry;

function enter() {
  const driver = encounterDriver(registration, "p4n");
  driver.next({ kind: "zoneSnapshot", zoneId: "3F0", elapsedMs: 0 });
  return driver;
}

it.each([
  ["6A4A", 0, "Go North Edge", "북쪽 구석으로"],
  ["6A4C", 0, "Go East Edge", "동쪽 구석으로"],
  ["6A4B", 0, "Go South Edge", "남쪽 구석으로"],
  ["6A4D", 0, "Go West Edge", "서쪽 구석으로"],
  ["6DAE", 2000, "North Knockback", "북쪽 넉백"],
  ["6DB0", 2000, "East Knockback", "동쪽 넉백"],
  ["6DAF", 2000, "South Knockback", "남쪽 넉백"],
  ["6DB1", 2000, "West Knockback", "서쪽 넉백"],
] as const)("renders Shift %s at the matching side and time", async (id, delay, en, ko) => {
  const driver = enter();
  const cast = driver.log(100, combatInput.cast(id, boss));
  const beforeDue = delay === 0 ? [] : driver.tick(100 + delay - 1).alerts;
  expect(beforeDue).toEqual([]);
  expect(cast.alerts.map(({ dueMs }) => dueMs)).toEqual(delay === 0 ? [100] : []);
  if (delay > 0) {
    driver.tick(100 + delay);
  }
  const [alert] = driver.alerts;
  expect(driver.alerts).toHaveLength(1);
  expect(alert?.dueMs).toBe(100 + delay);
  const i18n = await content.createI18n("en", registration.catalogs);
  for (const [language, text] of [
    ["en", en],
    ["ko", ko],
  ] as const) {
    for (const key of [alert?.messageKey, alert?.speechKey]) {
      expect(key).toBeDefined();
      expect(content.translate(i18n, key ?? "", { language })).toMatchObject({ text });
    }
  }
});

it("delays Well Pinax by four seconds and clears pending knockback after a wipe", () => {
  const driver = enter();
  driver.log(100, combatInput.cast("6A3E", boss));
  expect(driver.tick(4099).alerts).toEqual([]);
  expect(driver.tick(4100).alerts).toMatchObject([{ messageKey: "middleKnockback", dueMs: 4100 }]);
  driver.log(5000, combatInput.cast("6A3E", boss));
  driver.log(6000, "Director 21:80000000:4000000F:00:00:00:00");
  expect(driver.tick(9000).alerts).toEqual([]);
});
