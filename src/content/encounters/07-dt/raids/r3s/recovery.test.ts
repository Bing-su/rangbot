import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const entry = registry.find(({ id }) => id === "dt-raid-r3s");
if (entry === undefined) {
  throw new Error("Missing R3S registration");
}
const registration = entry;

function recovered(language: string, abilityId: string) {
  const run = encounterDriver(registration, "r3s-recovery", language);
  const boss = { id: "40000001", name: language === "en" ? "Brute Bomber" : "브루트 봄버" };
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4CE" });
  run.log(1000, combatInput.action(abilityId, boss));
  return { run, boss };
}

it.each(["en", "ko"])(
  "recovers first Doping and subsequent lariat guidance in %s",
  async (language) => {
    const { run, boss } = recovered(language, "9407");
    expect(run.upcoming().find((row) => row.id.endsWith("/middle-1340"))?.remainingMs).toBe(24700);
    expect(run.log(2000, combatInput.cast("93D9", boss)).alerts).toMatchObject([
      {
        messageKey: "inSpread",
        speechKey: "inSpread",
        severity: "info",
        dueMs: 2000,
        durationMs: 3000,
      },
    ]);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "inSpread", { language }).text).toBe(
      language === "en" ? "In + Spread" : "안으로 + 산개",
    );
    run.log(3000, "Director 21:80034E6C:4000000F:4CE:00:00:00");
    expect(run.upcoming()).toEqual([]);
    expect(run.failures).toEqual([]);
  },
);

it.each(["en", "ko"])(
  "recovers second Doping and preserves the special reminder in %s",
  async (language) => {
    const { run, boss } = recovered(language, "9427");
    expect(
      run
        .upcoming()
        .find((row) =>
          row.id.endsWith("/octoboom-bombarian-special-quadroboom-bombarian-special-3899"),
        )?.remainingMs,
    ).toBe(19100);
    run.log(2000, combatInput.cast("940A", boss));
    expect(run.tick(21999).alerts).toEqual([]);
    expect(run.tick(22000).alerts).toMatchObject([
      {
        messageKey: "global.stackWithPartner",
        speechKey: "global.stackWithPartner",
        severity: "alert",
        dueMs: 22000,
        durationMs: 7000,
      },
    ]);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "global.stackWithPartner", { language }).text).toBe(
      language === "en" ? "Stack With Partner" : "파트너와 쉐어",
    );
    run.log(23000, combatInput.cast("940A", boss));
    run.log(24000, "Director 21:80034E6C:4000000F:4CE:00:00:00");
    expect(run.upcoming()).toEqual([]);
    expect(run.tick(43000).alerts).toEqual([]);
    expect(run.failures).toEqual([]);
  },
);
