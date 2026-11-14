import { combatInput } from "$project/tests/helpers/combat-input";
import { log, run } from "$src/content/encounters/07-dt/hunts/test-support";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Pkuucha" };

it.each([
  ["9BB7", "outThenBehind", "info", 3000, "Out (then behind)", "밖으로 (그리고 뒤로)"],
  ["9BB8", "global.getBehind", "alert", 3000, "Get Behind", "뒤로 이동"],
  [
    "9B4D",
    "followJump",
    "info",
    3000,
    "Follow jump (then out => behind)",
    "돌진 따라가기 (그리고 밖 => 뒤로)",
  ],
  ["9B75", "outBehind", "alert", 6000, "Out => Behind", "밖 => 뒤로"],
  ["9B50", "global.aoe", "info", 10000, "AoE", "전체 공격"],
] as const)(
  "preserves %s timing, severity and bilingual display/speech",
  async (ability, key, severity, duration, en, ko) => {
    const { registration } = run("dt-hunt-pkuucha", []);
    const i18n = await content.createI18n("en", registration.catalogs);
    expect(content.translate(i18n, key, { language: "en" })).toMatchObject({ text: en });
    expect(content.translate(i18n, key, { language: "ko" })).toMatchObject({ text: ko });
    for (const name of ["Pkuucha", "프쿠차"]) {
      const { current } = run("dt-hunt-pkuucha", [
        log(2, 100, combatInput.cast(ability, { ...boss, name })),
      ]);
      expect(current.alerts).toMatchObject([
        { dueMs: 100, messageKey: key, speechKey: key, severity, durationMs: duration },
      ]);
    }
    expect(
      run("dt-hunt-pkuucha", [log(2, 100, combatInput.cast(ability, { ...boss, name: "Other" }))])
        .current.alerts,
    ).toEqual([]);
  },
);

it.each(["21", "22"])(
  "delays the %s follow-up by 1.2 seconds without requiring combat or a timeline",
  (type) => {
    const line = combatInput.action("9B75", boss).replace(/^21\|/, `${type}|`);
    const { frames, current } = run("dt-hunt-pkuucha", [
      log(2, 100, line),
      combatInput.tick(3, 1299),
      combatInput.tick(4, 1300),
    ]);
    expect(frames[2]?.alerts).toEqual([]);
    expect(current.alerts).toMatchObject([
      {
        dueMs: 1300,
        messageKey: "global.getBehind",
        speechKey: "global.getBehind",
        severity: "alert",
        durationMs: 3000,
      },
    ]);
    expect(current.structured).toBeUndefined();
  },
);

it("discards the old boss's pending follow-up when another Pkuucha starts a cast", () => {
  const { current } = run("dt-hunt-pkuucha", [
    log(2, 100, combatInput.action("9B75", boss)),
    log(3, 200, combatInput.cast("9BB7", { ...boss, id: "40000002" })),
    combatInput.tick(4, 1300),
  ]);
  expect(current.alerts).toEqual([]);
});
