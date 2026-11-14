import { combatInput } from "$project/tests/helpers/combat-input";
import { log, run } from "$src/content/encounters/07-dt/hunts/test-support";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Mica the Magical Mu" };
const cast = (sequence: number, time: number, ability: string) =>
  log(sequence, time, combatInput.cast(ability, boss));
const action = (sequence: number, time: number, ability: string) =>
  log(sequence, time, combatInput.action(ability, boss));

const positions = [
  [777, 583],
  [791, 583],
  [805, 583],
  [805, 603],
  [791, 603],
  [777, 603],
] as const;

const card = (sequence: number, number: number, x: string, y: string) => {
  const npc = (0x43ee + number - 1).toString(16).toUpperCase(),
    actor = (0x40000010 + sequence).toString(16).toUpperCase();
  return log(sequence, sequence, `261 105:Add:${actor}:BNpcID:${npc}:PosX:${x}:PosY:${y}`);
};

it("discards Mica's previous board when Deal starts again", () => {
  const { current } = run("dt-fate-mica", [
    ...positions.map(([x, y], index) => card(index + 2, index + 1, String(x), String(y))),
    cast(8, 100, "970A"),
    cast(9, 200, "9709"),
    cast(10, 300, "970A"),
  ]);
  expect(current.alerts).toEqual([]);
  expect(current.sharedState).toMatchObject({ cards: {}, safe: [], drawn: ["970A"] });
});

it("accepts a complete Mica card observation supplied as a Change record", () => {
  const { current } = run("dt-fate-mica", [
    ...positions.map(([x, y], index) => {
      const observation = card(index + 2, index + 1, String(x), String(y));
      return { ...observation, line: observation.line.replace(":Add:", ":Change:") };
    }),
    cast(8, 100, "970A"),
  ]);
  expect(current.alerts).toMatchObject([{ messageKey: "start_NW" }]);
});

it("moves an observed card without retaining its old slot or rejecting its replacement", () => {
  const cards = positions.flatMap(([x, y], index) =>
    index === 3 ? [] : [card(index + 2, index + 1, String(x), String(y))],
  );
  const { frames, current } = run("dt-fate-mica", [
    ...cards,
    log(8, 8, "261 105:Change:40000012:BNpcID:43EE:PosX:805:PosY:603"),
    card(9, 4, "777", "583"),
    cast(10, 100, "970A"),
  ]);
  expect(frames[6]?.sharedState).toMatchObject({
    cards: { SE: { id: "40000012", number: 1 } },
    conflicting: false,
  });
  expect(frames[6]?.sharedState?.["cards"]).not.toHaveProperty("NW");
  expect(current.alerts).toMatchObject([
    { messageKey: "start_SE", dueMs: 100, durationMs: 21000 },
    { messageKey: "three970A", dueMs: 100 },
  ]);
});

it("uses Mica's six source-positioned cards before seeing the boss and retains the later two-card order", async () => {
  const cards = positions.map(([x, y], index) => card(index + 2, index + 1, String(x), String(y))),
    { frames, current, registration } = run("dt-fate-mica", [
      ...cards,
      cast(8, 100, "970A"),
      cast(9, 200, "9711"),
      action(10, 300, "9716"),
    ]),
    i18n = await content.createI18n("en", registration.catalogs);
  expect(frames[7]?.alerts).toMatchObject([
    { messageKey: "start_NW", speechKey: "start_NW", dueMs: 100, durationMs: 21_000 },
  ]);
  expect(frames[8]?.alerts).toMatchObject([
    { messageKey: "two_NW_N", speechKey: "two_NW_N", dueMs: 200, durationMs: 12_000 },
  ]);
  expect(current.alerts).toMatchObject([
    { messageKey: "N", speechKey: "N", dueMs: 300, durationMs: 7000 },
  ]);
  expect(current.rootActorId).toBe("40000001");
  expect(content.translate(i18n, "two_NW_N", { language: "ko" })).toMatchObject({
    text: "북서 → 북쪽",
  });
});

it.each([
  ["970A", "SE", "SW", "N"],
  ["970B", "N", "SE", "SW"],
  ["970C", "NW", "NE", "S"],
  ["970D", "NE", "S", "NW"],
  ["970E", "SW", "N", "SE"],
  ["970F", "S", "NW", "NE"],
] as const)(
  "preserves three-card route %s and speaks only the initial instruction",
  (ability, first, second, third) => {
    const cards = positions.map(([x, y], index) =>
      card(index + 2, 6 - index, String(x), String(y)),
    );
    for (const type of ["21", "22"]) {
      const trick = combatInput.action("9716", boss).replace(/^21\|/, `${type}|`);
      const { frames, current } = run("dt-fate-mica", [
        ...cards,
        cast(8, 100, ability),
        log(9, 200, trick),
        log(10, 300, trick),
        log(11, 400, trick),
      ]);
      expect(frames[7]?.alerts).toMatchObject([
        { messageKey: `start_${first}`, durationMs: 21000 },
        { messageKey: `three${ability}`, severity: "info", durationMs: 21000 },
      ]);
      expect(frames[7]?.alerts.map((alert) => alert.speechKey)).toEqual([
        `start_${first}`,
        undefined,
      ]);
      expect(frames[8]?.alerts).toMatchObject([
        { messageKey: second, speechKey: second, dueMs: 200, durationMs: 7000 },
      ]);
      expect(frames[9]?.alerts).toMatchObject([
        { messageKey: third, speechKey: third, dueMs: 300, durationMs: 7000 },
      ]);
      expect(current.alerts).toEqual([]);
    }
  },
);

it.each(["missing", "conflicting", "empty-coordinate"])(
  "refuses Mica card coverage that is %s",
  (problem) => {
    const cards = positions.map(([x, y], index) =>
        card(
          index + 2,
          index + 1,
          problem === "empty-coordinate" && index === 0 ? "" : String(x),
          String(y),
        ),
      ),
      incomplete = problem === "missing" ? cards.slice(0, 5) : cards,
      inputs =
        problem === "conflicting"
          ? [...incomplete, card(8, 2, "777", "583"), cast(9, 100, "970A")]
          : [...incomplete, cast(problem === "missing" ? 7 : 8, 100, "970A")],
      { current } = run("dt-fate-mica", inputs);
    expect(current.alerts).toEqual([]);
    expect(current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
  },
);
