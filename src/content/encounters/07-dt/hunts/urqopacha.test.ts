import { combatInput } from "$project/tests/helpers/combat-input";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

import { log, run } from "./test-support";

vi.setConfig({ testTimeout: 5000 });

const player = { id: "10000001", name: "Player One" };
const nechuciho = { id: "40000001", name: "네추키호" };
const queenHawk = { id: "40000002", name: "여왕매벌" };
const kirlirger = { id: "40000003", name: "혐오스러운 키리게" };

const playerSnapshot = (job: number) => ({
  kind: "playerSnapshot",
  sequence: 2,
  elapsedMs: 0,
  playerId: player.id,
  job,
});

it.each([
  ["9A45", "behind", "global.goFront", 4100],
  ["9A46", "right", "whisper.leftThenFront", 2100],
  ["9A47", "front", undefined, 0],
] as const)(
  "uses the observed %s cleave order and impact deadline",
  (ability, direction, key, delay) => {
    const impact = combatInput.action("9A48", nechuciho);
    const { frames, current } = run("dt-hunt-nechuciho", [
      log(2, 100, combatInput.cast(ability, nechuciho)),
      log(3, 200, combatInput.cast("9A48", nechuciho)),
      log(4, 1700, impact),
      log(5, 1800, impact.replace(/^21\|/, "22|")),
      combatInput.tick(6, 1699 + Math.max(delay, 102)),
      combatInput.tick(7, 1700 + Math.max(delay, 102)),
      combatInput.tick(8, 1810 + Math.max(delay, 102)),
    ]);
    expect(frames[2]?.alerts).toMatchObject([
      { messageKey: `whisper.${direction}`, severity: "info", durationMs: 14000, dueMs: 200 },
    ]);
    expect(frames[5]?.alerts).toEqual([]);
    const delivered = frames[6]?.alerts.map(({ messageKey, dueMs }) => ({ messageKey, dueMs }));
    expect(delivered).toEqual(key === undefined ? [] : [{ messageKey: key, dueMs: 1700 + delay }]);
    expect(current.alerts).toEqual([]);
  },
);

it("falls back after mid-fight entry or replacement by a new Nechuciho", async () => {
  const replacement = { ...nechuciho, id: "40000004" };
  const { current, frames, registration } = run("dt-hunt-nechuciho", [
    log(2, 100, combatInput.cast("9A48", nechuciho)),
    log(3, 200, combatInput.cast("9A45", nechuciho)),
    log(4, 300, combatInput.cast("9A48", replacement)),
  ]);
  expect(frames[1]?.alerts).toMatchObject([{ messageKey: "whisper.unknown", dueMs: 100 }]);
  expect(current.alerts).toMatchObject([{ messageKey: "whisper.unknown", dueMs: 300 }]);
  const i18n = await content.createI18n("en", registration.catalogs);
  expect(content.translate(i18n, "whisper.unknown", { language: "en" }).text).toBe(
    "Dodge cleaves x4",
  );
  expect(content.translate(i18n, "whisper.unknown", { language: "ko" }).text).toBe(
    "장판 피하기 x4",
  );
});

it.each([false, true])(
  "never reuses an earlier Whisper order (previous impact seen %s)",
  (previousImpact) => {
    const impact = combatInput.action("9A48", nechuciho);
    const { frames } = run("dt-hunt-nechuciho", [
      log(2, 100, combatInput.cast("9A45", nechuciho)),
      log(3, 200, combatInput.cast("9A48", nechuciho)),
      ...(previousImpact ? [log(4, 1700, impact), combatInput.tick(5, 5800)] : []),
      log(6, 30000, combatInput.cast("9A48", nechuciho)),
      log(7, 32000, impact),
      combatInput.tick(8, 36100),
    ]);
    const [secondCast, secondImpact, afterReminder] = frames.slice(-3);
    expect(secondCast?.alerts).toMatchObject([{ messageKey: "whisper.unknown", dueMs: 30000 }]);
    expect(secondImpact?.alerts).toEqual([]);
    expect(afterReminder?.alerts).toEqual([]);
  },
);

it.each([
  [jobIds.PLD, true],
  [jobIds.MNK, false],
] as const)("limits the death sentence interrupt to capable jobs (%s)", (job, permitted) => {
  const { current } = run("dt-hunt-nechuciho", [
    playerSnapshot(job),
    log(3, 100, combatInput.cast("9A44", nechuciho)),
  ]);
  expect(current.alerts.map(({ messageKey }) => messageKey)).toEqual(
    permitted ? ["global.interruptTarget"] : [],
  );
});

it.each([
  ["871", "forward", "Forced March: Forward", "강제이동: 앞"],
  ["872", "backward", "Forced March: Backward", "강제이동: 뒤"],
  ["873", "left", "Forced March: Left", "강제이동: 왼쪽"],
  ["874", "right", "Forced March: Right", "강제이동: 오른쪽"],
] as const)(
  "announces Queen Hawk's %s status only on the local player",
  async (effect, dir, en, ko) => {
    const { frames, current, registration } = run("dt-hunt-queen-hawk", [
      playerSnapshot(jobIds.PLD),
      log(3, 100, combatInput.gain(effect, nechuciho, player)),
      log(4, 200, combatInput.gain(effect, queenHawk, { id: "10000002", name: "Other Player" })),
      log(5, 300, combatInput.gain(effect, queenHawk, player)),
    ]);
    const key = `march.${dir}`;
    expect(frames[2]?.alerts).toEqual([]);
    expect(frames[3]?.alerts).toEqual([]);
    expect(current.alerts).toMatchObject([
      { messageKey: key, speechKey: key, severity: "info", durationMs: 8000, dueMs: 300 },
    ]);
    const i18n = await content.createI18n("en", registration.catalogs);
    expect(content.translate(i18n, key, { language: "en" }).text).toBe(en);
    expect(content.translate(i18n, key, { language: "ko" }).text).toBe(ko);
  },
);

it.each([
  ["global.getOut", ["9A28", "9A23", "9A3C"]],
  ["global.getUnder", ["9A29", "9BC3", "9A27"]],
  ["global.getBehind", ["9A2A", "9A31", "9A72"]],
  ["global.goFront", ["9A2B", "9BC5", "9A35"]],
] as const)("recovers Kirlirger's %s without earlier accord casts", (key, abilities) => {
  for (const ability of abilities) {
    const { current } = run("dt-hunt-kirlirger", [
      log(2, 100, combatInput.cast(ability, kirlirger)),
    ]);
    expect(current.alerts).toMatchObject([{ messageKey: key, severity: "alert", dueMs: 100 }]);
  }
});
