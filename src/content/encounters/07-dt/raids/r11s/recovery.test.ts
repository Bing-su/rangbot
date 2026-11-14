import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { action, cast, marker, registration, tether, wipe } from "$project/tests/helpers/r11s";
import { content } from "$src/engine/content";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

describe.each(["en", "ko"])("%s recovery", (language) => {
  it.each([
    {
      name: "Charybdistopia",
      anchor: cast("B425"),
      next: "charybdistopia",
      remainingMs: 5000,
      follow: cast("B429"),
      messageKey: "global.bigAoe",
      severity: "info",
      durationMs: 6000,
      en: "big AoE!",
      ko: "강한 전체 공격!",
    },
    {
      name: "Meteorain",
      anchor: action("B434"),
      next: "meteor-markers-1",
      remainingMs: 1100,
      follow: marker("00F4"),
      messageKey: "meteorOnYou",
      severity: "alarm",
      durationMs: 3000,
      en: "Meteor on YOU",
      ko: "메테오 대상자",
    },
    {
      name: "Avalanche",
      anchor: action("B448"),
      next: "massive-meteor-x5",
      remainingMs: 1100,
      follow: cast("B44E"),
      messageKey: "towerWest",
      severity: "info",
      durationMs: 3000,
      en: "Tower Knockback to West",
      ko: "탑 넉백 서쪽으로",
    },
    {
      name: "Ecliptic",
      anchor: action("B452"),
      next: "mammoth-meteor-x2",
      remainingMs: 7100,
      follow: cast("B45A"),
      messageKey: "fourWayBehind",
      severity: "alert",
      durationMs: 3000,
      en: "Intercardinal Line Stack, Get behind",
      ko: "대각선 쉐어, 뒤로 가기",
    },
  ])("restores $name and its subsequent guidance", async (scenario) => {
    const run = encounterDriver(registration, "r11s-recovery", language);
    const bossName = language === "ko" ? "더 타이런트" : "The Tyrant";
    run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "52D" });
    run.next({
      kind: "playerSnapshot",
      elapsedMs: 0,
      playerId: "10FF0001",
      playerName: "Player",
      job: 24,
    });
    run.log(1000, scenario.anchor.replaceAll("The Tyrant", bossName));
    expect(run.upcoming().find((row) => row.id.endsWith(`/${scenario.next}`))?.remainingMs).toBe(
      scenario.remainingMs,
    );
    if (scenario.name === "Ecliptic") {
      run.log(1100, tether());
    }
    expect(run.log(2000, scenario.follow.replaceAll("The Tyrant", bossName)).alerts).toMatchObject([
      {
        messageKey: scenario.messageKey,
        speechKey: scenario.messageKey,
        severity: scenario.severity,
        durationMs: scenario.durationMs,
        dueMs: 2000,
      },
    ]);
    const locale = await content.createI18n(language, registration.catalogs);
    expect(content.translate(locale, scenario.messageKey, { language }).text).toBe(
      language === "ko" ? scenario.ko : scenario.en,
    );
    run.log(3000, wipe);
    expect(run.upcoming()).toEqual([]);
    expect(run.log(4000, cast("B45A", 1.5, bossName)).alerts).toMatchObject([
      { messageKey: "fourWay", dueMs: 4000 },
    ]);
    expect(run.failures).toEqual([]);
  });
});
