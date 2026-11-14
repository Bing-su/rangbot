import { combatInput } from "$project/tests/helpers/combat-input";
import { cast, driver, registration, wipe } from "$project/tests/helpers/r9s";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

it.each([
  ["en", "Vamp Fatale", "big AoE!"],
  ["ko", "뱀프 파탈", "강한 전체 공격!"],
])("recovers a cut start at Undead Deathmatch with %s follow-up", async (language, name, text) => {
  const run = driver(24, language);
  const boss = { id: "40000001", name };
  run.log(1000, combatInput.action("B3A0", boss));
  expect(run.upcoming().find((row) => row.id.endsWith("/bloody-bondage"))?.remainingMs).toBe(1200);
  expect(run.log(115000, cast("B344", boss)).alerts).toMatchObject([
    {
      messageKey: "global.bigAoe",
      speechKey: "global.bigAoe",
      severity: "info",
      durationMs: 3000,
      dueMs: 115000,
    },
  ]);
  const locale = await content.createI18n(language, registration.catalogs);
  expect(content.translate(locale, "global.bigAoe", { language }).text).toBe(text);
  run.log(116000, wipe);
  expect(run.upcoming()).toEqual([]);
  expect(run.failures).toEqual([]);
});

it.each([
  ["en", "Vamp Fatale", "Get Towers"],
  ["ko", "뱀프 파탈", "탑 들어가기"],
])(
  "recovers a missing branch at the Pulping cast with %s follow-up",
  async (language, name, text) => {
    const run = driver(24, language);
    const boss = { id: "40000001", name };
    run.log(0, "260 104:1:0:1:1");
    run.log(10, "260 104:1:1:1:1");
    run.tick(429410);
    run.log(439410, cast("B373", boss));
    expect(run.upcoming().find((row) => row.id.endsWith("/pulping-pulse-1"))?.remainingMs).toBe(
      4000,
    );
    run.log(439810, cast("B373", boss));
    expect(run.upcoming().find((row) => row.id.endsWith("/pulping-pulse-1"))?.remainingMs).toBe(
      3600,
    );
    expect(run.log(444410, cast("B3A0", boss)).alerts).toMatchObject([
      {
        messageKey: "global.getTowers",
        speechKey: "global.getTowers",
        severity: "alert",
        durationMs: 3000,
        dueMs: 444410,
      },
    ]);
    const locale = await content.createI18n(language, registration.catalogs);
    expect(content.translate(locale, "global.getTowers", { language }).text).toBe(text);
    run.log(445000, wipe);
    expect(run.upcoming()).toEqual([]);
    expect(run.failures).toEqual([]);
  },
);

it("does not treat a recurring Pulping cast as a cold-start anchor", () => {
  const run = driver();
  run.log(1000, cast("B373"));
  expect(run.upcoming()).toEqual([]);
  expect(run.tick(5000).alerts).toEqual([]);
});
