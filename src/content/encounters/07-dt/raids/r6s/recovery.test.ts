import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const entry = registry.find(({ id }) => id === "dt-raid-r6s");
if (entry === undefined) {
  throw new Error("Missing R6S registration");
}
const registration = entry;

it.each([
  ["en", "A668", "layer-1075", 16200, "Stack With Partner"],
  ["ko", "A668", "layer-1075", 16200, "파트너와 쉐어"],
  ["en", "A663", "double-style-4484", 20100, "Stack With Partner"],
  ["ko", "A663", "double-style-4484", 20100, "파트너와 쉐어"],
] as const)(
  "recovers %s Sugarscape %s and subsequent Color Clash guidance",
  async (language, anchor, next, remainingMs, text) => {
    const run = encounterDriver(registration, "r6s-recovery", language);
    const boss = { id: "40000001", name: language === "en" ? "Sugar Riot" : "슈거 라이엇" };
    run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4EB" });
    run.log(1000, combatInput.action(anchor, boss));
    expect(run.upcoming().find((row) => row.id.endsWith(`/${next}`))?.remainingMs).toBe(
      remainingMs,
    );
    expect(run.log(2000, combatInput.cast("A68D", boss)).alerts).toMatchObject([
      { messageKey: "storedPartners", dueMs: 2000, severity: "info", durationMs: 3000 },
    ]);
    expect(run.tick(19999).alerts).toEqual([]);
    expect(run.tick(20000).alerts).toMatchObject([
      {
        messageKey: "global.stackWithPartner",
        speechKey: "global.stackWithPartner",
        dueMs: 20000,
        severity: "alert",
        durationMs: 3000,
      },
    ]);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "global.stackWithPartner", { language }).text).toBe(text);
    run.log(21000, combatInput.cast("A68D", boss));
    run.log(22000, "Director 21:80000000:4000000F:00:00:00:00");
    expect(run.upcoming()).toEqual([]);
    expect(run.tick(39000).alerts).toEqual([]);
    expect(run.failures).toEqual([]);
  },
);
