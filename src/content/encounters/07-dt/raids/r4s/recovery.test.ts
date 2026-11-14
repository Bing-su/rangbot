import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const entry = registry.find(({ id }) => id === "dt-raid-r4s");
if (entry === undefined) {
  throw new Error("Missing R4S registration");
}
const registration = entry;

function driver(language: string) {
  const run = encounterDriver(registration, "r4s-recovery", language);
  const boss = { id: "40000001", name: language === "en" ? "Wicked Thunder" : "위키드 선더" };
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4D0" });
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: "10000001",
    playerName: "Player",
    job: 19,
  });
  return { run, boss };
}

it.each(["en", "ko"])(
  "recovers Transplant forecasts and subsequent Field guidance in %s",
  async (language) => {
    const { run, boss } = driver(language);
    expect(run.log(1000, combatInput.action("98D3", boss)).alerts).toMatchObject([
      {
        messageKey: "fieldDodge",
        speechKey: "fieldDodge",
        dueMs: 1000,
        durationMs: 3000,
        severity: "info",
      },
    ]);
    expect(
      run.upcoming().find((row) => row.id.endsWith("/fulminous-field-1-3239"))?.remainingMs,
    ).toBe(10200);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "fieldDodge", { language }).text).toBe(
      language === "en" ? "Dodge w/Partner x7" : "파트너와 함께 피하기 x7",
    );
    run.log(2000, combatInput.action("90FE", boss));
    run.log(5000, combatInput.action("98CD", boss));
    expect(run.log(8000, combatInput.action("98CD", boss)).alerts).toMatchObject([
      { messageKey: "global.spread", dueMs: 8000, durationMs: 3000, severity: "info" },
    ]);
    run.log(9000, "Director 21:80034E6C:4000000F:4D0:00:00:00");
    expect(run.upcoming()).toEqual([]);
    expect(run.failures).toEqual([]);
  },
);

it.each(["en", "ko"])(
  "recovers Cross Tail forecasts and the timely tank instruction in %s",
  async (language) => {
    const { run, boss } = driver(language);
    run.log(1000, combatInput.cast("95F2", boss));
    expect(
      run.upcoming().find((row) => row.id.endsWith("/cross-tail-switch-x10-4081"))?.remainingMs,
    ).toBe(5000);
    expect(run.tick(3999).alerts).toEqual([]);
    expect(run.tick(4000).alerts).toMatchObject([
      {
        messageKey: "tankLimitBreak",
        speechKey: "tankLimitBreak",
        dueMs: 4000,
        durationMs: 3000,
        severity: "alarm",
      },
    ]);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "tankLimitBreak", { language }).text).toBe(
      language === "en" ? "LB3!" : "탱 3단 리밋!",
    );
    run.log(5000, combatInput.cast("95F2", boss));
    run.log(6000, "Director 21:80034E6C:4000000F:4D0:00:00:00");
    expect(run.upcoming()).toEqual([]);
    expect(run.tick(8000).alerts).toEqual([]);
    expect(run.failures).toEqual([]);
  },
);
