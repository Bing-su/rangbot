import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const entry = registry.find(({ id }) => id === "dt-raid-r2s");
if (entry === undefined) {
  throw new Error("Missing R2S registration");
}
const registration = entry;
const boss = { id: "40000001", name: "Honey B. Lovely" };
const player = { id: "10000001", name: "Player" };
const spreadOther = "TargetIcon 1B:10000002:Other:0000:0000:0203:0000:0000:0000";
const heart = (effectId: string) => combatInput.gain(effectId, boss, player);

function driver() {
  const run = encounterDriver(registration, "r2s-recovery");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4CC" });
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 19,
  });
  return run;
}

it.each([
  ["en", "Honey B. Lovely", "Spreads & Towers"],
  ["ko", "허니 B. 러블리", "산개 / 기둥"],
])(
  "recovers both forecasts and subsequent personal guidance in %s",
  async (language, name, text) => {
    const run = driver();
    expect(run.upcoming()).toEqual([]);
    expect(run.log(1000, combatInput.action("9C25", { ...boss, name })).alerts).toEqual([]);
    expect(
      run.upcoming().find((row) => row.id.endsWith("/honey-b-live-2nd-beat-2539"))?.remainingMs,
    ).toBe(6300);
    const alerts = run.log(1100, heart("F53")).alerts;
    expect(alerts).toMatchObject([
      { messageKey: "heart.oneStart", speechKey: "heart.oneStart", dueMs: 1100, durationMs: 3000 },
    ]);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "heart.oneStart", { language })).toMatchObject({ text });
    run.log(1200, spreadOther);
    expect(run.tick(1300).alerts).toMatchObject([{ messageKey: "global.getTowers", dueMs: 1300 }]);
    expect(run.failures).toEqual([]);
  },
);

it("does not invent a personal assignment when only the second beat was recovered", () => {
  const run = driver();
  run.log(1000, combatInput.action("9C25", boss));
  run.log(1100, spreadOther);
  expect(run.tick(1200).alerts).toEqual([]);
});

it.each([
  ["en", "Honey B. Lovely", "Defamations"],
  ["ko", "허니 B. 러블리", "광역 대상자"],
])("keeps third-beat recovery advice generic and timely in %s", async (language, name, text) => {
  const run = driver();
  run.log(1000, combatInput.action("9C26", { ...boss, name }));
  expect(
    run.upcoming().find((row) => row.id.endsWith("/honey-b-live-3rd-beat-4128"))?.remainingMs,
  ).toBe(6300);
  run.log(1100, combatInput.gain("F5E", boss, { id: "10000002", name: "Other" }, "00", 26));
  expect(run.tick(21099).alerts).toEqual([]);
  expect(run.tick(21100).alerts).toMatchObject([
    {
      messageKey: "defamations",
      speechKey: "defamations",
      severity: "alert",
      dueMs: 21100,
      durationMs: 6000,
    },
  ]);
  const i18n = await content.createI18n(language, registration.catalogs);
  expect(content.translate(i18n, "defamations", { language })).toMatchObject({ text });
  run.log(22000, "Director 21:80034E6C:4000000F:4CC:00:00:00");
  expect(run.upcoming()).toEqual([]);
  expect(run.tick(47100).alerts).toEqual([]);
  expect(run.failures).toEqual([]);
});

it("preserves an observed assignment on a duplicate beat resolution", () => {
  const run = driver();
  run.log(1000, combatInput.action("9C25", boss));
  run.log(1100, heart("F53"));
  run.log(1200, combatInput.action("9C25", boss));
  run.log(1300, spreadOther);
  expect(run.tick(1400).alerts).toMatchObject([{ messageKey: "global.getTowers" }]);
});

it("does not regress the recovered beat on an older phase observation", () => {
  const run = driver();
  run.log(1000, combatInput.action("9C25", boss));
  run.log(1100, combatInput.action("9C24", boss));
  expect(run.log(1200, heart("F53")).alerts).toMatchObject([
    { messageKey: "heart.oneStart", dueMs: 1200 },
  ]);
});

it.each([combatInput.cast, combatInput.action])(
  "clears the second beat's role and pending markers on advancement (%#)",
  (transition) => {
    const run = driver();
    run.log(1000, combatInput.action("9C25", boss));
    run.log(1100, heart("F53"));
    run.log(1200, "TargetIcon 1B:10000001:Player:0000:0000:0203:0000:0000:0000");
    run.log(1250, transition("9C26", boss));
    expect(run.tick(1300).alerts).toEqual([]);
    run.log(2300, spreadOther);
    expect(run.tick(2400).alerts).toEqual([]);
  },
);

it("cancels a first-beat reminder when a later beat is established", () => {
  const run = driver();
  run.log(0, combatInput.cast("9C24", boss));
  run.log(100, heart("F53"));
  run.log(1000, combatInput.action("9C25", boss));
  expect(run.tick(17100).alerts).toEqual([]);
});

it("keeps the first-beat reminder across its own cast resolution and resets on wipe", () => {
  const run = driver();
  run.log(0, combatInput.cast("9C24", boss));
  run.log(100, heart("F53"));
  run.log(1500, combatInput.action("9C24", boss));
  expect(run.tick(17100).alerts).toMatchObject([{ messageKey: "heart.one", dueMs: 17100 }]);
  run.log(18000, combatInput.action("9C26", boss));
  run.log(19000, "Director 21:80034E6C:4000000F:4CC:00:00:00");
  run.log(20000, combatInput.cast("9C24", boss));
  run.log(20100, heart("F53"));
  expect(run.tick(37100).alerts).toMatchObject([{ messageKey: "heart.one", dueMs: 37100 }]);
});
