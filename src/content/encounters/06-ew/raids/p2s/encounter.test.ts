import { combatInput } from "$project/tests/helpers/combat-input";
import { type Session, encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Hippokampos" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const third = { id: "10000003", name: "Third" };
const zoneId = "3ED";

function registered() {
  const registration = registry.find(({ id }) => id === "ew-raid-p2s");
  if (registration === undefined) {
    throw new Error("P2S is missing from the content registry");
  }
  return registration;
}

function enter() {
  const driver = encounterDriver(registered(), "p2s");
  driver.next({ kind: "zoneSnapshot", zoneId, elapsedMs: 0 });
  driver.log(1, `ChangePrimaryPlayer 02:${player.id}:${player.name}`);
  return driver;
}

async function warnings(frame: Session) {
  const i18n = await content.createI18n("en", registered().catalogs);
  return frame.alerts.map(({ messageKey, severity, dueMs, values, durationMs, speechKey }) => {
    const en = content.translate(i18n, messageKey, { language: "en", values }).text;
    const ko = content.translate(i18n, messageKey, { language: "ko", values }).text;
    return { en, ko, severity, dueMs, durationMs, spoken: speechKey !== undefined };
  });
}

function tether(target: typeof player) {
  return `Tether 23:${boss.id}:${boss.name}:${target.id}:${target.name}:0000:0000:0054:0:0:0`;
}

function marker(id: string, target: typeof player) {
  return `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
}

it("shows both Avarice marks when the second arrives and voices only the personal assignment", async () => {
  const run = enter();
  run.log(134500, combatInput.gain("AD0", boss, player, "00", 23));
  expect(run.tick(134699).alerts).toEqual([]);
  expect(await warnings(run.log(134700, combatInput.gain("AD0", boss, other, "00", 23)))).toEqual([
    {
      en: "Avarice on YOU",
      ko: "내가 징 대상자",
      severity: "alert",
      dueMs: 134700,
      durationMs: 3000,
      spoken: true,
    },
    {
      en: "Marks: Player, Other",
      ko: "징: Player, Other",
      severity: "info",
      dueMs: 134700,
      durationMs: 3000,
      spoken: false,
    },
  ]);
  expect(run.tick(135000).alerts).toEqual([]);
  expect(run.tick(151499).alerts).toEqual([]);
  expect(await warnings(run.tick(151500))).toMatchObject([
    { en: "Away from Group", severity: "alarm", dueMs: 151500 },
  ]);

  run.log(364400, combatInput.gain("AD0", boss, third, "00", 23));
  expect(run.tick(364899).alerts).toEqual([]);
  expect(await warnings(run.tick(364900))).toEqual([
    {
      en: "Marks: Third, ???",
      ko: "징: Third, ???",
      severity: "info",
      dueMs: 364900,
      durationMs: 3000,
      spoken: true,
    },
  ]);
});

it("cancels an unresolved Avarice pair and its personal movement timer when the pull ends", () => {
  const run = enter();
  run.log(100, combatInput.gain("AD0", boss, player, "00", 23));
  run.log(200, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.tick(17100).alerts).toEqual([]);
  expect(run.alerts).toEqual([]);
});

it.each([true, false])(
  "uses a late personal flare for the current Coherence only (first effect observed %s)",
  async (effectObserved) => {
    const run = enter();
    run.log(69900, combatInput.cast("681B", boss, undefined, { castTimeSeconds: 12 }));
    expect(await warnings(run.log(70000, tether(player)))).toEqual([
      {
        en: "Flare Tether",
        ko: "플레어 선",
        severity: "info",
        dueMs: 70000,
        durationMs: 3000,
        spoken: true,
      },
    ]);
    expect(run.tick(75900).alerts).toEqual([]);
    if (effectObserved) {
      run.log(81900, combatInput.action("681B", boss));
    }

    run.log(425800, combatInput.cast("681B", boss, undefined, { castTimeSeconds: 12 }));
    if (effectObserved) {
      run.log(425900, tether(other));
    }
    expect(run.tick(431799).alerts).toEqual([]);
    expect(await warnings(run.tick(431800))).toEqual([
      {
        en: "Line Stack (behind tank)",
        ko: "직선 쉐어 (탱커 뒤로)",
        severity: "alert",
        dueMs: 431800,
        durationMs: 3000,
        spoken: true,
      },
    ]);
  },
);

it.each(["681A", "681C"])(
  "clears Coherence from the surviving %s impact when the cast and initial hit are lost",
  async (impact) => {
    const run = enter();
    run.log(70000, tether(player));
    const impactAtMs = impact === "681A" ? 82600 : 85100;
    run.log(impactAtMs, combatInput.action(impact, boss));
    run.log(425800, combatInput.cast("681B", boss, undefined, { castTimeSeconds: 12 }));
    expect(await warnings(run.tick(431800))).toMatchObject([
      { en: "Line Stack (behind tank)", dueMs: 431800 },
    ]);
  },
);

it.each([
  { offset: 0, opening: "0103", squareAcross: "0091", squareBoss: "0092", triangle: "0095" },
  { offset: 32, opening: "0123", squareAcross: "00B1", squareBoss: "00B2", triangle: "00B5" },
])("decodes Kampeos Harma with overhead marker offset $offset", async (sample) => {
  const run = enter();
  expect(run.log(26300, marker(sample.opening, other)).alerts).toEqual([]);
  expect(run.log(248000, marker(sample.squareAcross, other)).alerts).toEqual([]);
  const across = run.log(248001, marker(sample.squareAcross, player));
  expect(await warnings(across)).toMatchObject([
    { en: "#1 Square, go across", ko: "#1 네모, 보스 대각 발판으로", severity: "alarm" },
  ]);
  expect(across.alerts).toMatchObject([{ speechKey: "squareAcrossSpeech", values: { num: 1 } }]);
  expect(await warnings(run.log(248002, marker(sample.squareBoss, player)))).toMatchObject([
    { en: "#2 Square, boss tile", ko: "#2 네모, 보스 발판으로", severity: "alert" },
  ]);
  expect(await warnings(run.log(248003, marker(sample.triangle, player)))).toMatchObject([
    { en: "#1 Triangle", ko: "#1 세모", severity: "info" },
  ]);
});

it("keeps the source duration split for Channeling Flow and the cast-relative Shockwave warning", async () => {
  const run = enter();
  run.log(108200, combatInput.cast("682F", boss, undefined, { castTimeSeconds: 7.7 }));
  expect(run.tick(110899).alerts).toEqual([]);
  expect(await warnings(run.tick(110900))).toMatchObject([{ en: "Knockback", dueMs: 110900 }]);
  expect(run.log(171900, combatInput.gain("AD2", boss, other, "00", 13)).alerts).toEqual([]);
  expect(
    await warnings(run.log(172000, combatInput.gain("AD2", boss, player, "00", 13))),
  ).toMatchObject([{ en: "Arrow First", ko: "화살표 처리 먼저" }]);
  expect(
    await warnings(run.log(304400, combatInput.gain("AD5", boss, player, "00", 28))),
  ).toMatchObject([{ en: "Spread First", ko: "산개 먼저" }]);
});
