import examples from "$project/tests/fixtures/protocol-log-examples.json";
import { content } from "$src/engine/content";
import { replay } from "$src/engine/replay";
import { expect, it, vi } from "vite-plus/test";

import { registry } from "./registry";

vi.setConfig({ testTimeout: 5000 });

const positions = [
    [777, 583],
    [791, 583],
    [805, 583],
    [805, 603],
    [791, 603],
    [777, 603],
  ] as const,
  log = (sequence: number, elapsedMs: number, body: string) => ({
    kind: "log",
    sequence,
    elapsedMs,
    line: `[12:00:00.000] ${body}`,
  }),
  cast = (sequence: number, elapsedMs: number, ability: string, actor = "40000001") =>
    log(
      sequence,
      elapsedMs,
      `StartsCasting 14:${actor}:Boss:${ability}:Action:E0000000::1.50:0:0:0:0`,
    ),
  gain = (sequence: number, elapsedMs: number, effect: string, target = "40000001", seconds = 10) =>
    log(
      sequence,
      elapsedMs,
      `StatusAdd 1A:${effect}:Effect:${seconds}.00:40000001:Boss:${target}:Target:00:50000:50000`,
    ),
  card = (sequence: number, number: number, x: string, y: string) => {
    const npc = (0x43ee + number - 1).toString(16).toUpperCase(),
      actor = (0x40000010 + sequence).toString(16).toUpperCase();
    return log(sequence, sequence, `261 105:Add:${actor}:BNpcID:${npc}:PosX:${x}:PosY:${y}`);
  },
  action = (sequence: number, elapsedMs: number, ability: string) => {
    const example = examples.find(
      (entry) => entry.name === "Ability" && entry.line.startsWith("21|"),
    );
    if (example === undefined) {
      throw new Error("Missing action fixture");
    }
    return {
      kind: "log",
      sequence,
      elapsedMs,
      line: example.line.replace("|F67|", `|${ability}|`).replace("|40024FD1|", "|40000001|"),
    };
  },
  run = (id: string, inputs: readonly unknown[]) => {
    const registration = registry.find((entry) => entry.id === id);
    if (registration === undefined) {
      throw new Error(`Missing hunt ${id}`);
    }
    return {
      ...replay.run(registration.encounter, [
        { kind: "zoneSnapshot", sequence: 1, elapsedMs: 0, zoneId: registration.zoneIds[0] },
        ...inputs,
      ]),
      registration,
    };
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

it("retains Rrax's observed directions and translates its sequence in either content language", async () => {
  const { current, registration } = run("dt-hunt-rrax", [
      cast(2, 100, "912C"),
      cast(3, 200, "912D"),
      cast(4, 300, "912E"),
      cast(5, 400, "9132"),
    ]),
    i18n = await content.createI18n("en", registration.catalogs);
  expect(current.alerts).toMatchObject([{ messageKey: "sequenceLRL", durationMs: 11_500 }]);
  expect(current.sharedState).toEqual({ safe: [] });
  expect(content.translate(i18n, "sequenceLRL", { language: "en" })).toMatchObject({
    text: "Left → Right → Left",
  });
  expect(content.translate(i18n, "sequenceLRL", { language: "ko" })).toMatchObject({
    text: "왼쪽 → 오른쪽 → 왼쪽",
  });
  expect(current.world.combat).toBeUndefined();
});

it("reports an incomplete Rrax sequence without making up the missing attacks", () => {
  const { current } = run("dt-hunt-rrax", [cast(2, 100, "912C"), cast(3, 200, "9132")]);
  expect(current.alerts).toMatchObject([{ messageKey: "unknown" }]);
  expect(current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
});

it("shares Heshuala's stored buff evidence with its later release rule", () => {
  const { frames, current } = run("dt-hunt-heshuala", [
    gain(2, 100, "F89"),
    log(3, 200, "StatusRemove 1E:F8B:Charge:0.00:40000001:Boss:40000001:Boss:00:50000:50000"),
  ]);
  expect(frames.flatMap((frame) => frame.alerts).map((alert) => alert.messageKey)).toEqual([
    "laterIntercards",
    "intercards",
  ]);
  expect(current.sharedState).toEqual({ safe: null });
});

it("runs Pkuucha's source-derived follow-up out of combat without a timeline", () => {
  const { current } = run("dt-hunt-pkuucha", [
    action(2, 100, "9B75"),
    { kind: "tick", sequence: 3, elapsedMs: 1300 },
  ]);
  expect(current.alerts).toMatchObject([{ dueMs: 1300, messageKey: "behind" }]);
  expect(current.structured).toBeUndefined();
});

it("combines Forecaster yells, repeated climate revisions and casts from the same actor", async () => {
  const { current, registration } = run("dt-hunt-forecaster", [
      log(2, 100, "266 10A:4000a001:347d:425e"),
      log(3, 200, "266 10A:4000a001:347d:428a"),
      log(4, 300, "266 10A:4000a001:347d:428c"),
      cast(5, 400, "967C", "4000a001"),
    ]),
    i18n = await content.createI18n("en", registration.catalogs);
  expect(current.alerts).toMatchObject([
    { messageKey: "sequence_out_out_out", durationMs: 11_000 },
  ]);
  expect(current.contentFailures).toEqual([]);
  expect(content.translate(i18n, "sequence_out_out_out", { language: "ko" })).toMatchObject({
    text: "밖으로 → 밖으로 → 밖으로",
  });
});

it("does not announce a Forecaster sequence when its earlier yell was not observed", () => {
  const { current } = run("dt-hunt-forecaster", [cast(2, 100, "967C")]);
  expect(current.alerts).toEqual([]);
  expect(current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
});

it("uses SS personal-effect delays and original suppression without requiring player combat", () => {
  const { frames, current, registration } = run("dt-hunt-arch-aethereater", [
    log(2, 1, "ChangePrimaryPlayer 02:10FF0001:Player"),
    gain(3, 100, "102D", "10FF0001", 5),
    gain(4, 1500, "102D", "10FF0001", 1),
    { kind: "tick", sequence: 5, elapsedMs: 2100 },
  ]);
  expect(registration.zoneIds).toHaveLength(6);
  expect(frames.flatMap((frame) => frame.alerts)).toMatchObject([
    { dueMs: 2100, messageKey: "stop" },
  ]);
  expect(current.world.combat).toBeUndefined();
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
