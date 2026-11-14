import { combatInput } from "$project/tests/helpers/combat-input";
import { log, run } from "$src/content/encounters/07-dt/hunts/test-support";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Heshuala" };
const gain = (sequence: number, time: number, effect: string, target = boss) =>
  log(sequence, time, combatInput.gain(effect, boss, target));
const release = (sequence: number, time: number, target = boss) =>
  log(
    sequence,
    time,
    `StatusRemove 1E:F8B:Charge:0.00:40000001:Heshuala:${target.id}:${target.name}:00:50000:50000`,
  );

it.each([
  [
    "F89",
    "laterIntercards",
    "intercards",
    "(intercards later)",
    "(나중에 대각선)",
    "Intercards",
    "대각선",
  ],
  [
    "F8A",
    "laterCardinals",
    "cardinals",
    "(cardinals later)",
    "(나중에 십자방향)",
    "Cardinals",
    "십자방향",
  ],
] as const)(
  "retains and consumes %s with bilingual display and speech",
  async (effect, early, now, earlyEn, earlyKo, nowEn, nowKo) => {
    const { registration } = run("dt-hunt-heshuala", []);
    const i18n = await content.createI18n("en", registration.catalogs);
    expect(content.translate(i18n, early, { language: "en" })).toMatchObject({ text: earlyEn });
    expect(content.translate(i18n, early, { language: "ko" })).toMatchObject({ text: earlyKo });
    expect(content.translate(i18n, now, { language: "en" })).toMatchObject({ text: nowEn });
    expect(content.translate(i18n, now, { language: "ko" })).toMatchObject({ text: nowKo });
    for (const name of ["Heshuala", "헤쉬왈라"]) {
      const target = { ...boss, name };
      const { frames, current } = run("dt-hunt-heshuala", [
        gain(2, 100, effect, target),
        release(3, 200, target),
        release(4, 300, target),
      ]);
      expect(frames[1]?.alerts).toMatchObject([
        { messageKey: early, speechKey: early, severity: "info", dueMs: 100, durationMs: 3000 },
      ]);
      expect(frames[2]?.alerts).toMatchObject([
        { messageKey: now, speechKey: now, severity: "alert", dueMs: 200, durationMs: 3000 },
      ]);
      expect(current.alerts).toEqual([]);
      expect(current.sharedState).toEqual({ safe: null });
    }
  },
);

it("keeps only the latest stored shape across successive releases", () => {
  const { frames, current } = run("dt-hunt-heshuala", [
    gain(2, 100, "F89"),
    gain(3, 200, "F8A"),
    release(4, 300),
    gain(5, 400, "F89"),
    release(6, 500),
  ]);
  expect(frames.flatMap((frame) => frame.alerts).map((alert) => alert.messageKey)).toEqual([
    "laterIntercards",
    "laterCardinals",
    "cardinals",
    "laterIntercards",
    "intercards",
  ]);
  expect(current.sharedState).toEqual({ safe: null });
});

it.each(["Heshuala", "헤쉬왈라"])("announces Electrical Overload from %s immediately", (name) => {
  const { current } = run("dt-hunt-heshuala", [
    log(2, 100, combatInput.cast("98C1", { ...boss, name })),
  ]);
  expect(current.alerts).toMatchObject([
    {
      messageKey: "global.aoe",
      speechKey: "global.aoe",
      severity: "info",
      dueMs: 100,
      durationMs: 3000,
    },
  ]);
});

it("does not infer a shape on a cold release or reuse it for a replacement boss", () => {
  const { frames, current } = run("dt-hunt-heshuala", [
    release(2, 100),
    gain(3, 200, "F89"),
    log(4, 300, combatInput.cast("98C1", { ...boss, id: "40000002" })),
    release(5, 400, { ...boss, id: "40000002" }),
  ]);
  expect(frames[1]?.alerts).toEqual([]);
  expect(current.alerts).toEqual([]);
  expect(current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
});

it("ignores another actor's effects and casts", () => {
  const other = { id: "40000002", name: "Other" };
  const { frames, current } = run("dt-hunt-heshuala", [
    gain(2, 100, "F89", other),
    release(3, 200, other),
    log(4, 300, combatInput.cast("98C1", other)),
    release(5, 400),
  ]);
  expect(frames.flatMap((frame) => frame.alerts)).toEqual([]);
  expect(current.sharedState).toEqual({ safe: null });
});
