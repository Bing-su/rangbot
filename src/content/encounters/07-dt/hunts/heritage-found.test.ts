import { combatInput } from "$project/tests/helpers/combat-input";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

import { log, run } from "./test-support";

vi.setConfig({ testTimeout: 5000 });

const urna = { id: "40000001", name: "가변 항아리" };
const atticus = { id: "40000002", name: "선구자 아티커스" };
const player = { id: "10000001", name: "Player One" };

it.each([
  ["FE7", "98C5", "repel", "out", "Forced knockback => Out", "강제 넉백 => 밖으로"],
  ["FE7", "98C7", "attract", "out", "Forced draw-in => Out", "강제 끌어당김 => 밖으로"],
  ["FE8", "98C6", "attract", "in", "Forced draw-in => In", "강제 끌어당김 => 안으로"],
  ["FE8", "98C8", "repel", "in", "Forced knockback => In", "강제 넉백 => 안으로"],
] as const)(
  "consumes local Urna charge %s on cast %s",
  async (effect, ability, magnet, move, en, ko) => {
    const { current, frames, registration } = run("dt-hunt-urna-variabilis", [
      { kind: "playerSnapshot", sequence: 2, elapsedMs: 0, playerId: player.id, job: jobIds.PLD },
      log(3, 100, combatInput.gain(effect, urna, player)),
      log(4, 200, combatInput.cast(ability, urna)),
      log(5, 300, combatInput.gain(effect, urna, { id: "10000002", name: "Other Player" })),
      log(6, 400, combatInput.cast(ability, urna)),
    ]);
    const key = "magneticCleave";
    const values = { magnet, move };
    expect(frames[3]?.alerts).toMatchObject([
      { messageKey: key, speechKey: key, values, durationMs: 8000, dueMs: 200 },
    ]);
    expect(current.alerts).toMatchObject([
      { messageKey: `move.${move}`, durationMs: 8000, dueMs: 400 },
    ]);
    const i18n = await content.createI18n("en", registration.catalogs);
    expect(content.translate(i18n, key, { language: "en", values }).text).toBe(en);
    expect(content.translate(i18n, key, { language: "ko", values }).text).toBe(ko);
  },
);

const breathYell = (sequence: number, time: number, yell: string, actor = atticus.id) =>
  log(sequence, time, `266 10A:${actor}:3364:${yell}`);

it("uses the third Atticus yell received just after the cast and clears the route on impact", async () => {
  const { current, frames, registration } = run("dt-hunt-atticus", [
    breathYell(2, 100, "41EA"),
    breathYell(3, 200, "41EB"),
    log(4, 300, combatInput.cast("985B", atticus)),
    breathYell(5, 450, "41EC"),
    combatInput.tick(6, 499),
    combatInput.tick(7, 500),
    log(8, 1800, combatInput.action("985B", atticus)),
    log(9, 12000, combatInput.cast("985B", atticus)),
    combatInput.tick(10, 12200),
  ]);
  const values = { first: "front", second: "right", third: "left" };
  expect(frames[5]?.alerts).toEqual([]);
  expect(frames[6]?.alerts).toMatchObject([
    { messageKey: "triple", speechKey: "triple", values, dueMs: 500, durationMs: 9800 },
  ]);
  expect(current.alerts).toEqual([]);
  const i18n = await content.createI18n("en", registration.catalogs);
  expect(content.translate(i18n, "triple", { language: "en", values }).text).toBe(
    "Start Left => Front",
  );
  expect(content.translate(i18n, "triple", { language: "ko", values }).text).toBe(
    "왼쪽 시작 => 앞",
  );
});

it.each([
  [["41F9", "41FA", "41FB"], "rotate", "Start Left => Front => Right (Keep Rotating)"],
  [
    ["41F9", "41FC", "41FD"],
    "holdSecondThenFirst",
    "Start Left => Front => Right (for 2) => Front",
  ],
  [["41FE", "4201", "4202"], "holdFirstForTwo", "Start Left => Front (for 2) => Left => Right"],
  [["41FE", "41FF", "4200"], "holdFirstThenSecond", "Start Left => Front (for 3) => Right"],
  [["4203", "4204", "4205"], "holdSecondThenThird", "Start Left => Front => Right (for 2) => Left"],
  [["4203", "4206", "4207"], "holdFirstThenThird", "Start Left => Front (for 3) => Left"],
] as const)("maps all six Atticus second-trio orders (%j)", async (yells, key, text) => {
  const { current, registration } = run("dt-hunt-atticus", [
    breathYell(2, 100, "41EA"),
    breathYell(3, 200, "41EB"),
    breathYell(4, 300, "41EC"),
    ...yells.map((yell, index) => breathYell(5 + index, 400 + 100 * index, yell)),
    log(8, 700, combatInput.cast("985B", atticus)),
    combatInput.tick(9, 900),
  ]);
  expect(current.alerts).toMatchObject([{ messageKey: key, dueMs: 900, durationMs: 16800 }]);
  const i18n = await content.createI18n("en", registration.catalogs);
  const values = { first: "front", second: "right", third: "left" };
  expect(content.translate(i18n, key, { language: "en", values }).text).toBe(text);
});

it("leaves an Atticus route unknown if its yells came from a different actor", () => {
  const { current } = run("dt-hunt-atticus", [
    breathYell(2, 100, "41EA", "40000003"),
    breathYell(3, 200, "41EB", "40000003"),
    breathYell(4, 300, "41EC", "40000003"),
    log(5, 400, combatInput.cast("985B", atticus)),
    combatInput.tick(6, 600),
  ]);
  expect(current.alerts).toEqual([]);
});

it.each([
  ["41EC", "985B", "front", "right", "left"],
  ["41F1", "985C", "right", "left", "front"],
  ["41F7", "985D", "left", "right", "front"],
] as const)(
  "recovers Atticus's first trio from the cast and yell %s",
  (yell, castId, first, second, third) => {
    const { current } = run("dt-hunt-atticus", [
      breathYell(2, 100, yell),
      log(3, 200, combatInput.cast(castId, atticus)),
      combatInput.tick(4, 400),
    ]);
    expect(current.alerts).toMatchObject([
      { messageKey: "triple", values: { first, second, third }, dueMs: 400, durationMs: 9800 },
    ]);
  },
);

it("uses later positional yells and tolerates a duplicate without delaying the full route", () => {
  const { current, frames } = run("dt-hunt-atticus", [
    breathYell(2, 100, "41EC"),
    breathYell(3, 110, "41EC"),
    log(4, 200, combatInput.cast("985B", atticus)),
    breathYell(5, 350, "4201"),
    combatInput.tick(6, 399),
    combatInput.tick(7, 400),
  ]);
  expect(frames[5]?.alerts).toEqual([]);
  expect(current.alerts).toMatchObject([
    {
      messageKey: "holdFirstForTwo",
      dueMs: 400,
      durationMs: 16800,
      values: { first: "front", second: "right", third: "left" },
    },
  ]);
});

it("keeps the shared opening route when the second trio is ambiguous", async () => {
  const { current, registration } = run("dt-hunt-atticus", [
    breathYell(2, 100, "41EB"),
    breathYell(3, 150, "41F9"),
    breathYell(4, 160, "41F9"),
    log(5, 200, combatInput.cast("985B", atticus)),
    combatInput.tick(6, 400),
  ]);
  const values = { first: "front", second: "right", third: "left" };
  expect(current.alerts).toMatchObject([
    { messageKey: "openingOnly", speechKey: "openingOnly", values, dueMs: 400, durationMs: 9800 },
  ]);
  const i18n = await content.createI18n("en", registration.catalogs);
  expect(content.translate(i18n, "openingOnly", { language: "en", values }).text).toBe(
    "First three: Start Left => Front",
  );
  expect(content.translate(i18n, "openingOnly", { language: "ko", values }).text).toBe(
    "처음 3회: 왼쪽 시작 => 앞",
  );
});

it("does not guess an Atticus opening from incompatible yells", () => {
  const { current } = run("dt-hunt-atticus", [
    breathYell(2, 100, "41EB"),
    breathYell(3, 110, "41EE"),
    log(4, 200, combatInput.cast("985B", atticus)),
    combatInput.tick(5, 400),
  ]);
  expect(current.alerts).toEqual([]);
});

it("consumes Atticus yells even when the impact is missing", () => {
  const { frames, current } = run("dt-hunt-atticus", [
    breathYell(2, 100, "41EB"),
    breathYell(3, 150, "4201"),
    log(4, 200, combatInput.cast("985B", atticus)),
    combatInput.tick(5, 400),
    breathYell(6, 450, "41EC"),
    log(7, 20000, combatInput.cast("985B", atticus)),
    combatInput.tick(8, 20200),
  ]);
  expect(frames[4]?.alerts).toMatchObject([{ messageKey: "holdFirstForTwo", dueMs: 400 }]);
  expect(current.alerts).toEqual([]);
});
