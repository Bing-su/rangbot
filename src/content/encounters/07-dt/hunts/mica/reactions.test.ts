import { combatInput } from "$project/tests/helpers/combat-input";
import { log, run } from "$src/content/encounters/07-dt/hunts/test-support";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const boss = { id: "40000001", name: "Mica the Magical Mu" };

it("suppresses repeated puddle casts for exactly one second", () => {
  const line = combatInput.cast("972F", boss);
  const { frames, current } = run("dt-fate-mica", [
    log(2, 100, line),
    log(3, 1099, line),
    log(4, 1100, line),
  ]);
  expect(frames[1]?.alerts).toMatchObject([{ messageKey: "dodgePuddles", dueMs: 100 }]);
  expect(frames[2]?.alerts).toEqual([]);
  expect(current.alerts).toMatchObject([{ messageKey: "dodgePuddles", dueMs: 1100 }]);
});

it.each([
  ["9732", "global.aoe", "info", "AoE", "전체 공격"],
  ["972F", "dodgePuddles", "alert", "Dodge puddles", "장판 피하기"],
  ["972B", "inThenOut", "info", "In => Out", "안으로 => 밖으로"],
  ["9728", "outThenIn", "info", "Out => In", "밖으로 => 안으로"],
  [
    "9725",
    "proteanTwice",
    "info",
    "Protean x2 (avoid => move into first cleaves)",
    "부채꼴 2번 (피하고 => 첫 부채꼴 자리로)",
  ],
] as const)(
  "preserves cast %s severity, timing, bilingual display and speech",
  async (ability, key, severity, en, ko) => {
    const { registration } = run("dt-fate-mica", []);
    const i18n = await content.createI18n("en", registration.catalogs);
    expect(content.translate(i18n, key, { language: "en" })).toMatchObject({ text: en });
    expect(content.translate(i18n, key, { language: "ko" })).toMatchObject({ text: ko });
    for (const name of ["Mica the Magical Mu", "마술다람쥐 마이카"]) {
      const { current } = run("dt-fate-mica", [
        log(2, 100, combatInput.cast(ability, { ...boss, name })),
      ]);
      expect(current.alerts).toMatchObject([
        { messageKey: key, speechKey: key, severity, dueMs: 100, durationMs: 3000 },
      ]);
    }
    expect(
      run("dt-fate-mica", [log(2, 100, combatInput.cast(ability, { ...boss, name: "Other" }))])
        .current.alerts,
    ).toEqual([]);
  },
);

it.each([
  ["972D", "global.getOut"],
  ["972A", "global.getIn"],
  ["9727", "global.move"],
] as const)(
  "accepts both action packet types and suppresses %s across them for one second",
  (ability, key) => {
    const single = combatInput.action(ability, boss);
    const multiple = single.replace(/^21\|/, "22|");
    const { frames, current } = run("dt-fate-mica", [
      log(2, 100, multiple),
      log(3, 1099, single),
      log(4, 1100, single),
    ]);
    expect(frames[1]?.alerts).toMatchObject([
      { messageKey: key, speechKey: key, dueMs: 100, severity: "alert", durationMs: 3000 },
    ]);
    expect(frames[2]?.alerts).toEqual([]);
    expect(current.alerts).toMatchObject([{ messageKey: key, dueMs: 1100 }]);
  },
);

it.each([
  ["19", "10000001", "global.tankCleaveOnYou"],
  ["19", "10000002", "global.tankCleave"],
  ["36", "10000002", "global.tankCleave"],
  ["24", "10000002", "global.avoidTankCleave"],
  ["25", "10000001", "global.tankCleaveOnYou"],
] as const)("selects the cleave instruction for job %s and target %s", (job, targetId, key) => {
  const line = combatInput.cast("9731", boss, { id: targetId, name: "Player" });
  const { frames, current } = run("dt-fate-mica", [
    log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
    log(
      3,
      0,
      `PlayerStats 0C:${job}:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6`,
    ),
    log(4, 100, line),
    log(5, 1099, line),
    log(6, 1100, line),
  ]);
  expect(frames[3]?.alerts).toMatchObject([
    { messageKey: key, speechKey: key, severity: "info", dueMs: 100, durationMs: 3000 },
  ]);
  expect(frames[4]?.alerts).toEqual([]);
  expect(current.alerts).toMatchObject([{ messageKey: key, dueMs: 1100 }]);
});
