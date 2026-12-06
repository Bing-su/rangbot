import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Hydaelyn" };
const player = { id: "10000001", name: "Player" };
function setup() {
  const registered = registry.find(({ id }) => id === "ew-trial-hydaelyn");
  if (registered === undefined) {
    throw new Error("Hydaelyn is missing from the content registry");
  }
  const driver = encounterDriver(registered, "hydaelyn");
  driver.next({ kind: "zoneSnapshot", zoneId: "3E3", elapsedMs: 0 });
  driver.log(1, "ChangePrimaryPlayer 02:10000001:Player");
  return { driver, catalogs: registered.catalogs };
}

it("uses the delayed holy marker, consumes Crystallize, and renders both languages", async () => {
  const { driver, catalogs } = setup();
  driver.log(100, combatInput.action("659C", boss, { targetIndex: 1, targetCount: 8 }));
  driver.log(150, combatInput.action("659C", boss, { targetIndex: 2, targetCount: 8 }));
  driver.log(1000, combatInput.cast("6C0C", boss));
  driver.log(4200, combatInput.gain("8E1", boss, player, "1B5"));
  driver.tick(6699);
  expect(driver.alerts.map(({ messageKey }) => messageKey)).toEqual(["crystallize"]);
  driver.tick(6700);
  driver.tick(8400);
  driver.log(10000, combatInput.cast("6C0C", boss));
  driver.tick(17400);

  expect(driver.failures).toEqual([]);
  expect(driver.alerts.map(({ messageKey, dueMs }) => [messageKey, dueMs])).toEqual([
    ["crystallize", 100],
    ["mantle", 6700],
    ["checkMantle", 17400],
  ]);
  const [crystal, mantle] = driver.alerts;
  expect(mantle).toMatchObject({ dueMs: 6700, durationMs: 6500 });
  const i18n = await content.createI18n("en", catalogs);
  for (const [key, values, en, ko] of [
    [crystal?.messageKey, crystal?.values, "Crystallize: Spread", "크리스탈화: 산개"],
    [crystal?.speechKey, crystal?.values, "Crystallize: Spread", "크리스탈화: 산개"],
    [mantle?.messageKey, mantle?.values, "In => Spread", "안으로 => 산개"],
    [mantle?.speechKey, mantle?.values, "In then Spread", "안으로 그리고 산개"],
  ] as const) {
    expect(content.translate(i18n, key ?? "", { values, language: "en" }).text).toBe(en);
    expect(content.translate(i18n, key ?? "", { values, language: "ko" }).text).toBe(ko);
  }
});

it("keeps the first Mantle neutral without its marker and still warns for observed Crystallize", () => {
  const { driver } = setup();
  driver.log(10, "260 104:0:1:0:1");
  driver.log(25100, combatInput.cast("6C0C", boss));
  expect(driver.tick(32500).alerts).toMatchObject([{ messageKey: "checkMantle" }]);
  driver.log(36200, combatInput.action("65C8", boss));
  driver.log(45000, combatInput.action("659E", boss));
  driver.log(54000, combatInput.cast("6C0C", boss));
  expect(driver.tick(61400).alerts).toMatchObject([
    { messageKey: "mantle", values: { position: "check", crystal: "partyStack" } },
  ]);
});

it("cancels the delayed Exodus raidwide at a wipe", () => {
  const { driver } = setup();
  driver.log(100, combatInput.action("65BB", boss));
  driver.log(1000, "Director 21:80000000:4000000F:00:00:00:00");
  driver.tick(5100);
  expect(driver.alerts).toEqual([]);
});
