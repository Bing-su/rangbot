import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

it("calls Ania on the target and distinguishes both Algedon directions", async () => {
  const registered = registry.find(({ id }) => id === "ew-trial-zodiark");
  if (registered === undefined) {
    throw new Error("Zodiark is missing from the content registry");
  }
  const driver = encounterDriver(registered, "zodiark", "ko");
  const boss = { id: "40000001", name: "조디아크" };
  const player = { id: "10000001", name: "Player" };
  driver.next({ kind: "zoneSnapshot", zoneId: "3E0", elapsedMs: 0 });
  driver.log(1, "ChangePrimaryPlayer 02:10000001:Player");
  driver.log(100, combatInput.cast("6B62", boss, player));
  driver.log(200, combatInput.cast("67D1", boss));
  driver.log(300, combatInput.cast("67D2", { ...boss, name: "Other Boss" }));
  driver.log(400, combatInput.cast("67D2", boss));

  expect(driver.failures).toEqual([]);
  expect(driver.alerts.map(({ messageKey, dueMs }) => [messageKey, dueMs])).toEqual([
    ["global.tankBusterOnYou", 100],
    ["algedonNe", 200],
    ["algedonNw", 400],
  ]);

  const translator = await content.createI18n("en", registered.catalogs);
  for (const [alert, en, ko] of [
    [driver.alerts[1], "Go NE (knockback)", "북동쪽으로 (넉백)"],
    [driver.alerts[2], "Go NW (knockback)", "북서쪽으로 (넉백)"],
  ] as const) {
    for (const key of [alert?.messageKey, alert?.speechKey]) {
      expect(content.translate(translator, key ?? "", { language: "en" }).text).toBe(en);
      expect(content.translate(translator, key ?? "", { language: "ko" }).text).toBe(ko);
    }
  }
});
