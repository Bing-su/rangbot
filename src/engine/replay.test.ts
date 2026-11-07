import wireFixture from "$project/tests/fixtures/ordered-input.json";
import { example } from "$project/tests/fixtures/synthetic-example/encounter";
import fixture from "$project/tests/fixtures/synthetic-example/replay.toml?raw";
// Fixed synthetic replay times and event indices are intentional.
import { parse } from "smol-toml";
import { describe, expect, it, vi } from "vite-plus/test";
import { z } from "zod";

import { replay } from "./replay";
import type { RuleContext } from "./session/encounter-log-rule";
import { session } from "./session/session";

vi.setConfig({ testTimeout: 5000 });

const testEncounter = {
  timeline: 'timeline 1 "Language probe" {}',

  zoneId: "86",
  encounterLogRules: [
    {
      id: "language",
      scope: "encounter",
      on: { eventKind: "gameLog", match: { code: "0038", text: "rangbot probe" } },
      alert: { messageKey: "language" },
      resolve: ({ context }: RuleContext) => ({ language: context.logLanguage }),
    },
  ],
};

describe("encounter replay", () => {
  it("replays language-sensitive triggers with the selected log language", () => {
    const events = [
        { elapsedMs: 0, kind: "log", line: "[12:00:00.000] Territory 01:86:Zone", sequence: 1 },
        {
          elapsedMs: 1,
          kind: "log",
          line: "[12:00:00.000] ChatLog 00:0038::rangbot probe",
          sequence: 2,
        },
      ],
      plain = replay.run(testEncounter, events, { logLanguage: "ko" }),
      ordered = replay.runOrdered(
        testEncounter,
        "source",
        events.map((event) => ({ ...event, imported: false, sourceId: "source" })),
        { logLanguage: "ko" },
      );
    expect(plain.current.alerts[0]?.values).toEqual({ language: "ko" });
    expect(ordered.current.session.alerts[0]?.values).toEqual({ language: "ko" });
    expect(() => replay.run(testEncounter, events, { logLanguage: "" })).toThrow(
      "Too small: expected string to have >=1 characters",
    );
  });

  it("changes session context without changing its previous state", () => {
    const previous = session.create(testEncounter),
      updated = session.setContext(previous, { logLanguage: "ko" });
    expect(previous.context.logLanguage).toBe("unknown");
    expect(updated.context.logLanguage).toBe("ko");
    expect(Object.isFrozen(updated.context)).toBe(true);
    expect(Object.isFrozen(updated.context.options)).toBe(true);
    expect(() =>
      session.setContext(previous, { logLanguage: "en", options: { example: "a".repeat(257) } }),
    ).toThrow("Too big: expected string to have <=256 characters");
    expect(() => session.setContext(previous, { logLanguage: "" })).toThrow(
      "Too small: expected string to have >=1 characters",
    );
  });
  it("replays the shared host protocol through the ordered adapter", () => {
    const first = replay.runOrdered(example, "act-1", wireFixture),
      second = replay.runOrdered(example, "act-1", wireFixture),
      [zone, , loss] = first.frames;
    expect(first).toStrictEqual(second);
    expect(zone?.state.session.zoneId).toBe("123");
    expect(loss?.state.session.zoneId).toBeUndefined();
    expect(loss?.outcome).toBe("processed");
  });

  it("reports discontinuities during ordered replay", () => {
    const [zone, , loss] = wireFixture,
      result = replay.runOrdered(example, "act-1", [zone, loss]),
      [, discontinuity] = result.frames;
    expect(discontinuity?.outcome).toBe("discontinuity");
    expect(result.current.session.zoneId).toBeUndefined();
  });

  it("reproduces timeline, delayed alert, and source-loss reset", () => {
    const { events } = z.strictObject({ events: z.array(z.unknown()) }).parse(parse(fixture)),
      first = replay.run(example, events),
      second = replay.run(example, events),
      [, cast, due] = first.frames;
    expect(first).toStrictEqual(second);
    expect(cast).toBeDefined();
    expect(due).toBeDefined();
    if (cast === undefined || due === undefined) {
      throw new Error("Replay did not produce the expected frames");
    }
    expect(session.upcoming(cast, 3)[0]).toStrictEqual({ id: "incoming", remainingMs: 10_000 });
    expect(due.alerts).toStrictEqual([
      {
        scope: "encounter",
        dueMs: 1000,
        instruction: { column: 2, kind: "arenaGrid3x3", north: "top", row: 0 },
        messageKey: "move",
      },
    ]);
    expect(session.upcoming(first.current, 3)).toStrictEqual([]);
    expect(first.current.zoneId).toBeUndefined();
  });

  it("rejects invalid, malformed, and out-of-order replay input", () => {
    expect(() => replay.run(example, {})).toThrow("Invalid input: expected array, received object");
    expect(() =>
      replay.run(example, [
        { elapsedMs: 0, kind: "log", line: "[12:00:00.000] StartsCasting 14:missing", sequence: 1 },
      ]),
    ).toThrow("Invalid supported ACT log line");
    expect(() =>
      replay.run(example, [
        { elapsedMs: 1, kind: "tick", sequence: 1 },
        { elapsedMs: 0, kind: "tick", sequence: 2 },
      ]),
    ).toThrow(/out of order/);
  });
});
