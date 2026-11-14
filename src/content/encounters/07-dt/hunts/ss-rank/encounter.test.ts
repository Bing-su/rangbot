import { combatInput } from "$project/tests/helpers/combat-input";
import { gain, log, run } from "$src/content/encounters/07-dt/hunts/test-support";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Arch Aethereater" };
const cast = (sequence: number, time: number, ability: string, source = boss) =>
  log(sequence, time, combatInput.cast(ability, source));

it.each(["9A57", "9A58", "9B9F", "9BA0"])(
  "preserves the source SS AoE callout for %s",
  async (ability) => {
    const { current, registration } = run("dt-hunt-arch-aethereater", [cast(2, 100, ability)]),
      instance = await content.createI18n("en", registration.catalogs);
    expect(current.alerts).toMatchObject([
      {
        messageKey: "global.aoe",
        dueMs: 100,
        severity: "info",
        durationMs: 3000,
        speechKey: "global.aoe",
      },
    ]);
    expect(current.contentFailures).toEqual([]);
    expect(content.translate(instance, "global.aoe", { language: "en" })).toMatchObject({
      text: "AoE",
    });
    expect(content.translate(instance, "global.aoe", { language: "ko" })).toMatchObject({
      text: "전체 공격",
    });
  },
);

it("uses SS personal-effect delays and original suppression without requiring player combat", () => {
  const { frames, current, registration } = run("dt-hunt-arch-aethereater", [
    log(2, 1, "ChangePrimaryPlayer 02:10FF0001:Player"),
    gain(3, 100, "102D", "10FF0001", 5),
    gain(4, 1500, "102D", "10FF0001", 1),
    { kind: "tick", sequence: 5, elapsedMs: 2100 },
  ]);
  expect(registration.zoneIds).toHaveLength(6);
  expect(frames.flatMap((frame) => frame.alerts)).toMatchObject([
    {
      dueMs: 2100,
      messageKey: "global.stopMoving",
      speechKey: "global.stopMoving",
      severity: "alarm",
      durationMs: 3000,
    },
  ]);
  expect(current.world.combat).toBeUndefined();
});

it.each([
  ["9A5C", "awayFromFront", 3000, "Away From Front", "대상 전방 피하기"],
  ["9B96", "global.getUnder", 3000, "Get Under", "대상 아래로"],
  ["9B9D", "global.getOut", 3000, "Out", "밖으로"],
  ["9A53", "rightUnder", 7500, "Right => Get Under", "오른쪽 => 보스 아래로"],
  ["9A56", "leftUnder", 7500, "Left => Get Under", "왼쪽 => 보스 아래로"],
  ["9A54", "leftOut", 7500, "Left => Out", "왼쪽 => 밖으로"],
  ["9A55", "rightOut", 7500, "Right => Out", "오른쪽 => 밖으로"],
] as const)(
  "preserves %s bilingual callout timing and duration",
  async (ability, key, duration, en, ko) => {
    const { registration } = run("dt-hunt-arch-aethereater", []);
    const i18n = await content.createI18n("en", registration.catalogs);
    expect(content.translate(i18n, key, { language: "en" })).toMatchObject({ text: en });
    expect(content.translate(i18n, key, { language: "ko" })).toMatchObject({ text: ko });
    for (const name of ["Arch Aethereater", "크리스탈라이저 군주"]) {
      const { current } = run("dt-hunt-arch-aethereater", [
        cast(2, 100, ability, { ...boss, name }),
      ]);
      expect(current.alerts).toMatchObject([
        { messageKey: key, speechKey: key, severity: "alert", dueMs: 100, durationMs: duration },
      ]);
    }
    expect(
      run("dt-hunt-arch-aethereater", [cast(2, 100, ability, { ...boss, name: "Other" })]).current
        .alerts,
    ).toEqual([]);
  },
);

it.each([
  ["10000001", "Player", "global.stackOnYou"],
  ["10000002", "Other", "global.stackOnPlayer"],
  ["E0000000", "", "global.stackMarker"],
] as const)("announces Obliterate for target %s", (id, name, key) => {
  const { current } = run("dt-hunt-arch-aethereater", [
    log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
    log(3, 100, combatInput.cast("9A5B", boss, { id, name })),
  ]);
  expect(current.alerts).toMatchObject([
    { messageKey: key, speechKey: key, severity: "alert", dueMs: 100, durationMs: 3000 },
  ]);
});

it.each([
  ["102D", "global.stopMoving", "alarm"],
  ["102E", "frozen", "info"],
] as const)(
  "warns three seconds before %s expires and allows the next application after suppression",
  (effect, key, severity) => {
    const { frames, current } = run("dt-hunt-arch-aethereater", [
      log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
      gain(3, 100, effect, "10000002", 5),
      gain(4, 100, effect, "10000001", 5),
      combatInput.tick(5, 2099),
      combatInput.tick(6, 2100),
      gain(7, 5099, effect, "10000001", 3),
      gain(8, 5100, effect, "10000001", 3),
    ]);
    expect(frames[4]?.alerts).toEqual([]);
    expect(frames[5]?.alerts).toMatchObject([
      { messageKey: key, speechKey: key, severity, dueMs: 2100, durationMs: 3000 },
    ]);
    expect(frames[6]?.alerts).toEqual([]);
    expect(current.alerts).toMatchObject([{ messageKey: key, dueMs: 5100 }]);
  },
);

it("cancels pending personal reminders when the observed boss is replaced", () => {
  const { current } = run("dt-hunt-arch-aethereater", [
    log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
    cast(3, 0, "9A57"),
    gain(4, 100, "102D", "10000001", 5),
    cast(5, 200, "9A57", { ...boss, id: "40000002" }),
    combatInput.tick(6, 2100),
  ]);
  expect(current.alerts).toEqual([]);
});
