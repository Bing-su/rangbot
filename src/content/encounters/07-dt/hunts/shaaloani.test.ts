import { combatInput } from "$project/tests/helpers/combat-input";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

import { log, run } from "./test-support";

vi.setConfig({ testTimeout: 5000 });

const sansheya = { id: "40000001", name: "산셰야" };
const keheni = { id: "40000002", name: "케헤니헤야메위" };
const yehehe = { id: "40000003", name: "예헤헤토와포" };

it.each([
  ["9AB1", "global.rightThenLeft", 6700, "Right => Left", "오른쪽 => 왼쪽"],
  ["9AB2", "global.leftThenRight", 6700, "Left => Right", "왼쪽 => 오른쪽"],
  ["9979", "haloLeft", 7300, "Right => Left + In", "오른쪽 => 왼쪽 + 안"],
  ["997B", "haloRight", 7300, "Left => Right + In", "왼쪽 => 오른쪽 + 안"],
  ["997A", "veilLeft", 7300, "Right => Left + Out", "오른쪽 => 왼쪽 + 바깥"],
  ["997C", "veilRight", 7300, "Left => Right + Out", "왼쪽 => 오른쪽 + 바깥"],
] as const)(
  "announces Sansheya's %s sequence from the cast alone",
  async (id, key, durationMs, en, ko) => {
    const { current, registration } = run("dt-hunt-sansheya", [
      log(2, 100, combatInput.cast(id, sansheya)),
    ]);
    expect(current.alerts).toMatchObject([
      { messageKey: key, speechKey: key, severity: "alert", durationMs, dueMs: 100 },
    ]);
    const i18n = await content.createI18n("en", registration.catalogs);
    expect(content.translate(i18n, key, { language: "en" }).text).toBe(en);
    expect(content.translate(i18n, key, { language: "ko" }).text).toBe(ko);
  },
);

it("announces the local player's upcoming pyretic exactly 3 seconds early", () => {
  const player = { id: "10000001", name: "Player One" };
  const other = { id: "10000002", name: "Player Two" };
  const { current, frames } = run("dt-hunt-sansheya", [
    { kind: "playerSnapshot", sequence: 2, elapsedMs: 0, playerId: player.id, job: jobIds.PLD },
    log(3, 100, combatInput.gain("102C", sansheya, other, "00", 18.0)),
    log(4, 200, combatInput.gain("102C", sansheya, player, "00", 18.25)),
    combatInput.tick(5, 15449),
    combatInput.tick(6, 15450),
  ]);
  expect(frames[4]?.alerts).toEqual([]);
  expect(current.alerts).toMatchObject([
    { messageKey: "global.stopMoving", severity: "alarm", durationMs: 6000, dueMs: 15450 },
  ]);
});

it.each([
  ["871", "forward", "Forward", "앞"],
  ["872", "backward", "Backward", "뒤"],
  ["873", "left", "Left", "왼쪽"],
  ["874", "right", "Right", "오른쪽"],
] as const)(
  "announces Keheni's %s march immediately and 4 seconds early",
  async (effect, direction, en, ko) => {
    const player = { id: "10000001", name: "Player One" };
    const { current, frames, registration } = run("dt-hunt-keheniheyamewi", [
      { kind: "playerSnapshot", sequence: 2, elapsedMs: 0, playerId: player.id, job: jobIds.PLD },
      log(3, 100, combatInput.gain(effect, keheni, player, "00", 8.25)),
      combatInput.tick(4, 4349),
      combatInput.tick(5, 4350),
    ]);
    expect(frames[2]?.alerts).toMatchObject([
      { messageKey: "marchLater", values: { direction }, severity: "info", dueMs: 100 },
    ]);
    expect(frames[3]?.alerts).toEqual([]);
    expect(current.alerts).toMatchObject([
      { messageKey: "march", values: { direction }, severity: "info", dueMs: 4350 },
    ]);
    const i18n = await content.createI18n("en", registration.catalogs);
    expect(
      content.translate(i18n, "marchLater", { language: "en", values: { direction } }).text,
    ).toBe(`Forced March: ${en} (later)`);
    expect(content.translate(i18n, "march", { language: "ko", values: { direction } }).text).toBe(
      `강제이동: ${ko}`,
    );
  },
);

it.each([
  ["96E8", ["back", "left"], ["back", "right"]],
  ["96E9", ["front", "right"], ["front", "left"]],
  ["96EA", ["right", "left"], ["left", "right"]],
  ["96EB", ["left", "right"], ["right", "left"]],
] as const)(
  "consumes each Yehehe windup in order and keeps the %s reminder on impact",
  (ability, left, right) => {
    const impact = combatInput.action(ability, yehehe);
    const { current, frames } = run("dt-hunt-yehehetoauapyo", [
      log(2, 100, combatInput.gain("FBD", yehehe, yehehe)),
      log(3, 200, combatInput.gain("FC0", yehehe, yehehe)),
      log(4, 300, combatInput.cast(ability, yehehe)),
      log(5, 1800, impact),
      combatInput.tick(6, 2799),
      combatInput.tick(7, 2800),
      log(8, 3000, combatInput.cast(ability, yehehe)),
    ]);
    expect(frames[3]?.alerts).toMatchObject([
      {
        messageKey: "cleave",
        values: { first: left[0], second: left[1] },
        severity: "info",
        durationMs: 6000,
      },
    ]);
    expect(frames[5]?.alerts).toEqual([]);
    expect(frames[6]?.alerts).toMatchObject([{ messageKey: `side.${left[1]}`, dueMs: 2800 }]);
    expect(current.alerts).toMatchObject([
      { messageKey: "cleave", values: { first: right[0], second: right[1] }, dueMs: 3000 },
    ]);
  },
);

it("does not reuse the previous Yehehe direction when the next turn was missed", async () => {
  const { current, frames, registration } = run("dt-hunt-yehehetoauapyo", [
    log(2, 100, combatInput.gain("FBF", yehehe, yehehe)),
    log(3, 200, combatInput.cast("96EB", yehehe)),
    log(4, 6200, combatInput.cast("96EB", yehehe)),
    log(5, 7700, combatInput.action("96EB", yehehe)),
    combatInput.tick(6, 8700),
  ]);
  expect(frames[3]?.alerts).toMatchObject([{ messageKey: "side.unknown", dueMs: 6200 }]);
  expect(current.alerts).toEqual([]);
  const i18n = await content.createI18n("en", registration.catalogs);
  const values = { first: "back", second: "left" };
  expect(content.translate(i18n, "cleave", { language: "en", values }).text).toBe("Back => Left");
  expect(content.translate(i18n, "cleave", { language: "ko", values }).text).toBe("뒤 => 왼쪽");
});
