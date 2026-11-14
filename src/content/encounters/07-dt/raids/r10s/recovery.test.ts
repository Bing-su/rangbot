import { action, driver, marker, red, registration, wipe } from "$project/tests/helpers/r10s";
import { content } from "$src/engine/content";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

describe.each(["en", "ko"])("%s recovery", (language) => {
  it.each([
    {
      id: "B5D9",
      next: "transition-xtreme-spectacular-line",
      remainingMs: 7800,
      messageKey: "global.spread",
      severity: "info",
      en: "Spread",
      ko: "산개",
    },
    {
      id: "B381",
      next: "snaking-alley-oop-inferno-1",
      remainingMs: 12000,
      messageKey: "global.spread",
      severity: "info",
      en: "Spread",
      ko: "산개",
    },
    {
      id: "B5AE",
      next: "insane-air-2-insane-air-1",
      remainingMs: 14900,
      messageKey: "finalSpreadStack",
      severity: "alert",
      en: "Out + Spread => Stack Near Blue",
      ko: "밖으로 + 산개 => 블루 가까이 모이기",
    },
  ])("restores the forecast and subsequent personal guidance at $id", async (scenario) => {
    const run = driver(24, language);
    const source = { ...red, name: language === "ko" ? "레드 핫" : "Red Hot" };
    run.log(1000, action(scenario.id, source));
    expect(run.upcoming().find((row) => row.id.endsWith(`/${scenario.next}`))?.remainingMs).toBe(
      scenario.remainingMs,
    );
    expect(run.log(2000, marker("0294")).alerts).toMatchObject([
      {
        messageKey: scenario.messageKey,
        speechKey: scenario.messageKey,
        severity: scenario.severity,
        dueMs: 2000,
        durationMs: 3000,
      },
    ]);
    const locale = await content.createI18n(language, registration.catalogs);
    expect(content.translate(locale, scenario.messageKey, { language }).text).toBe(
      language === "ko" ? scenario.ko : scenario.en,
    );
    run.log(3000, wipe);
    expect(run.upcoming()).toEqual([]);
    expect(run.log(4000, marker("0294")).alerts).toMatchObject([
      { messageKey: "global.spread", severity: "info" },
    ]);
    expect(run.failures).toEqual([]);
  });
});
