import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Phoinix" };
const entry = registry.find(({ id }) => id === "ew-raid-p3n");
if (entry === undefined) {
  throw new Error("P3N is missing from the content registry");
}
const registration = entry;

function enter() {
  const driver = encounterDriver(registration, "p3n");
  driver.next({ kind: "zoneSnapshot", zoneId: "3EE", elapsedMs: 0 });
  return driver;
}

function ash(heading: string) {
  return `20|2026-11-27T00:00:00.0000000+00:00|40000002|Sparkfledged|66AB|Ashen Eye|E0000000||5.000|100|100|0|${heading}|0123456789abcdef`;
}

it("announces the opposite of the second heading, then the first heading, once per Fledgling Flight", async () => {
  const driver = enter();
  const flight = combatInput.action("66AA", boss, { targetIndex: 0, targetCount: 2 });
  expect(driver.log(100, ash("0")).alerts).toEqual([]);
  driver.log(1000, flight);
  expect(driver.log(10200, ash("3.14159")).alerts).toEqual([]);
  const { alerts } = driver.log(12100, ash("1.5708"));
  expect(alerts).toMatchObject([
    {
      messageKey: "ashenEye",
      speechKey: "ashenEye",
      values: { first: "W", second: "N" },
      dueMs: 12100,
    },
  ]);
  const i18n = await content.createI18n("en", registration.catalogs);
  const values = { first: "W", second: "N" };
  expect(content.translate(i18n, "ashenEye", { language: "en", values })).toMatchObject({
    text: "West => North",
  });
  expect(content.translate(i18n, "ashenEye", { language: "ko", values })).toMatchObject({
    text: "서쪽 => 북쪽",
  });
  expect(driver.log(14100, ash("0")).alerts).toEqual([]);
  expect(driver.log(16100, ash("-1.5708")).alerts).toEqual([]);
  driver.log(60000, flight);
  driver.log(68900, ash("0"));
  expect(driver.log(70800, ash("-1.5708")).alerts).toMatchObject([
    { messageKey: "ashenEye", values: { first: "E", second: "S" } },
  ]);
});

it.each([1, 2])("withholds directions if Ashen Eye %i is missing", (missing) => {
  const driver = enter();
  driver.log(239600, combatInput.action("66AA", boss));
  // The source effects land at 253.8, 255.7, 257.7, and 259.7 seconds.
  if (missing !== 1) {
    driver.log(248800, ash("3.14159"));
  }
  if (missing !== 2) {
    driver.log(250700, ash("1.5708"));
  }
  driver.log(252700, ash("0"));
  driver.log(254700, ash("-1.5708"));
  expect(driver.alerts).toEqual([]);
});

it("withholds directional advice for a missing heading and clears incomplete evidence on wipe", () => {
  const driver = enter();
  const flight = combatInput.action("66AA", boss);
  driver.log(1000, flight);
  driver.log(10200, ash(""));
  const missing = driver.log(12100, ash("0"));
  expect(missing.alerts).toEqual([]);
  expect(missing.ruleTrace).toContainEqual(
    expect.objectContaining({ reason: "insufficientEvidence" }),
  );
  driver.log(20000, flight);
  driver.log(29200, ash("0"));
  driver.log(30000, "Director 21:80000000:4000000F:00:00:00:00");
  expect(driver.log(31100, ash("0")).alerts).toEqual([]);
});
