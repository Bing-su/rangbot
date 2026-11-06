import { action, cast, log, run } from "$src/content/encounters/07-dt/hunts/test-support";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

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

it("uses Mica's six source-positioned cards before seeing the boss and retains the later two-card order", async () => {
  const cards = positions.map(([x, y], index) => card(index + 2, index + 1, String(x), String(y))),
    { frames, current, registration } = run("dt-fate-mica", [
      ...cards,
      cast(8, 100, "970A"),
      cast(9, 200, "9711"),
      action(10, 300, "9716"),
    ]),
    i18n = await content.createI18n("en", registration.catalogs);
  expect(frames[7]?.alerts).toMatchObject([{ messageKey: "start_NW", durationMs: 21_000 }]);
  expect(frames[8]?.alerts).toMatchObject([{ messageKey: "two_NW_N", durationMs: 12_000 }]);
  expect(current.alerts).toMatchObject([{ messageKey: "N", durationMs: 7000 }]);
  expect(current.rootActorId).toBe("40000001");
  expect(content.translate(i18n, "two_NW_N", { language: "ko" })).toMatchObject({
    text: "북서 → 북쪽",
  });
});

it("preserves Mica's source three-card pattern", () => {
  const cards = positions.map(([x, y], index) => card(index + 2, 6 - index, String(x), String(y))),
    { current } = run("dt-fate-mica", [...cards, cast(8, 100, "970A")]);
  expect(current.alerts).toMatchObject([
    { messageKey: "start_SE" },
    { messageKey: "three970A", severity: "info" },
  ]);
});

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
