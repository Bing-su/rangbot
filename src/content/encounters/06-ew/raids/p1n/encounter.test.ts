import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other Player" };
const boss = { id: "40000001", name: "Erichthonios" };

function setup(language = "en") {
  const registered = registry.find(({ id }) => id === "ew-raid-p1n");
  if (registered === undefined) {
    throw new Error("P1N is missing from the content registry");
  }
  const driver = encounterDriver(registered, "p1n", language);
  driver.next({ kind: "zoneSnapshot", zoneId: "3EA", elapsedMs: 0 });
  driver.log(1, "ChangePrimaryPlayer 02:10000001:Player");
  return { driver, catalogs: registered.catalogs };
}

it.each([
  ["en", "6DA2", "Erichthonios", "global.goLeft"],
  ["ko", "6DA3", "에리크토니오스", "global.goRight"],
  ["en", "65F4", "Erichthonios", "global.aoe"],
  ["en", "65E9", "Erichthonios", "global.aoe"],
  ["en", "65EA", "Erichthonios", "global.aoe"],
  ["en", "6DA2", "Other Boss", undefined],
] as const)("routes %s cast %s from %s", (language, id, name, expected) => {
  const { driver } = setup(language);
  driver.log(100, combatInput.cast(id, { ...boss, name }));
  expect(driver.alerts.map(({ messageKey }) => messageKey)).toEqual(
    expected === undefined ? [] : [expected],
  );
});

it.each([
  ["0001", player, "global.knockback"],
  ["0001", other, undefined],
  ["003E", other, "global.stackMarker"],
] as const)("handles marker %s on %j", (marker, target, expected) => {
  const { driver } = setup();
  driver.log(100, `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${marker}:0000:0000:0000`);
  expect(driver.alerts.map(({ messageKey }) => messageKey)).toEqual(
    expected === undefined ? [] : [expected],
  );
});

it.each([
  ["19", "global.tankBusterOnPlayer"], // PLD
  ["24", "global.tankBusterOnPlayer"], // WHM
  ["34", "global.tankBusterOnPlayer"], // SAM
  ["36", "global.tankBusterOnPlayer"], // BLU
  ["25", undefined], // BLM
] as const)("applies Heavy Hand's mitigation role filter for job %s", (job, expected) => {
  const { driver } = setup();
  driver.log(
    10,
    `PlayerStats 0C:${job}:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6`,
  );
  driver.log(100, combatInput.cast("65F3", boss, other));
  expect(driver.alerts.map(({ messageKey }) => messageKey)).toEqual(
    expected === undefined ? [] : [expected],
  );
});

it.each([
  ["AB3", "00", player, "Get hit by red", "빨간색 맞기"],
  ["AB4", "00", player, "Get hit by blue", "파란색 맞기"],
  ["893", "14C", other, "Stand on light", "흰색 바닥 위에 서기"],
  ["893", "14B", other, "Stand on fire", "빨간색 바닥 위에 서기"],
] as const)(
  "renders status %s count %s in both languages",
  async (effect, count, target, en, ko) => {
    const { driver, catalogs } = setup();
    driver.log(100, combatInput.gain(effect, boss, target, count));
    expect(driver.failures).toEqual([]);
    expect(driver.alerts).toHaveLength(1);
    const alert = driver.alerts[0];
    expect(alert).toMatchObject({ dueMs: 100, severity: "alert" });
    const i18n = await content.createI18n("en", catalogs);
    for (const [language, text] of [
      ["en", en],
      ["ko", ko],
    ] as const) {
      for (const key of [alert?.messageKey, alert?.speechKey]) {
        expect(key).toBeDefined();
        expect(content.translate(i18n, key ?? "", { language })).toMatchObject({ text });
      }
    }
  },
);

it("does not call Intemperance colors for another player", () => {
  const { driver } = setup();
  driver.log(100, combatInput.gain("AB3", boss, other));
  expect(driver.alerts).toEqual([]);
});
