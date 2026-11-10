import wireFixture from "$project/tests/fixtures/ordered-input.json";
import { example } from "$project/tests/fixtures/synthetic-example/encounter";
import fixture from "$project/tests/fixtures/synthetic-example/replay.toml?raw";
import { array, assert, constant, integer, oneof, property, record } from "fast-check";
// Fixed synthetic replay times and event indices are intentional.
import { parse } from "smol-toml";
import { describe, expect, it, vi } from "vite-plus/test";
import { z } from "zod";

import { replay } from "./replay";
import type { RuleContext } from "./session/encounter-log-rule";
import { session } from "./session/session";

vi.setConfig({ testTimeout: 5000 });

const testEncounter = {
  timeline: 'timeline 2 "Language probe" {}',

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

const generatedInputs = array(
  record({
    advanceMs: integer({ min: 0, max: 6000 }),
    input: oneof(
      constant({ kind: "tick" } as const),
      constant({ kind: "reset" } as const),
      constant({ kind: "sourceLost" } as const),
      constant({ kind: "log", line: "[12:00:00.000] Territory 01:86:Zone" } as const),
      constant({
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:0038::rangbot probe",
      } as const),
    ),
  }),
  { maxLength: 12 },
).map((steps) => {
  // Start with an observable alert so even a short reset/loss sequence exercises retained state.
  let elapsedMs = 1;
  const events = steps.map(({ advanceMs, input }, index) => {
    elapsedMs += advanceMs;
    return { ...input, elapsedMs, sequence: index + 3 };
  });
  events.unshift(
    { kind: "log", line: "[12:00:00.000] Territory 01:86:Zone", elapsedMs: 0, sequence: 1 },
    {
      kind: "log",
      line: "[12:00:00.000] ChatLog 00:0038::rangbot probe",
      elapsedMs: 1,
      sequence: 2,
    },
  );
  return events;
});

describe("encounter replay", () => {
  it("matches ordered replay for generated event/time/reset sequences without modifying inputs", () => {
    assert(
      property(generatedInputs, (events) => {
        const original = structuredClone(events),
          plain = replay.run(testEncounter, events),
          ordered = replay.runOrdered(
            testEncounter,
            "source",
            events.map((event) => {
              if (event.kind === "log") {
                return { ...event, sourceId: "source", imported: false };
              }
              return { ...event, sourceId: "source" };
            }),
          );
        expect(ordered.frames.map((frame) => frame.state.session)).toStrictEqual(plain.frames);
        expect(ordered.current.session).toStrictEqual(plain.current);
        expect(ordered.frames.every((frame) => frame.outcome === "processed")).toBe(true);
        expect(replay.run(testEncounter, events)).toStrictEqual(plain);
        expect(events).toStrictEqual(original);
      }),
      { numRuns: 100 },
    );
  });

  it("retains each generated replay frame after subsequent inputs", () => {
    assert(
      property(generatedInputs, (events) => {
        const result = replay.run(testEncounter, events);
        // Replaying each prefix checks old Maps and nested state too, without serializing away their contents.
        for (const [index, frame] of result.frames.entries()) {
          expect(frame).toStrictEqual(
            replay.run(testEncounter, events.slice(0, index + 1)).current,
          );
        }
      }),
      { numRuns: 50 },
    );
  });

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
