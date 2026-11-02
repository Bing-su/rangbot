/* oxlint-disable one-var -- Golden traces keep event order and cancellation steps visible. */
import { parse } from "smol-toml";
import { describe, expect, it } from "vite-plus/test";
import { z } from "zod";

import inputAdapter from "../../../../../engine/input-adapter";
import replay from "../../../../../engine/replay";
import session from "../../../../../engine/session";
import e3n from "./encounter";
import fixtureSource from "./replay.toml?raw";
import sourceManifest from "./source.toml?raw";

const fixtureEvent = z.object({
    elapsedMs: z.number(),
    expected: z.array(z.string()),
    kind: z.enum(["log", "tick"]),
    line: z.string().optional(),
    sequence: z.number(),
  }),
  fixture = z
    .object({
      events: z.array(fixtureEvent),
    })
    .parse(parse(fixtureSource)),
  inputs = fixture.events.map(({ expected: _expected, ...event }) => event),
  replayFixture = () => replay.run(e3n, inputs, { logLanguage: "en" });

describe("E3N source-complete synthetic replay", () => {
  it("matches all 13 source triggers and both loop boundaries deterministically", () => {
    const first = replayFixture(),
      second = replayFixture();
    expect(first).toEqual(second);
    expect(first.frames.map((frame) => frame.alerts.map((alert) => alert.messageKey))).toEqual(
      fixture.events.map((event) => event.expected),
    );
    expect(first.frames[3]?.timeline.originMs).toBe(0);
    expect(first.frames[26]?.timeline.originMs).toBe(259_600);
    expect(first.current.timeline.originMs).toBe(519_200);
    expect(session.upcoming(first.current, 2)).toEqual([
      { id: "underseaQuake", remainingMs: 0 },
      { id: "drenchingPulse", remainingMs: 9200 },
    ]);
    expect(parse(sourceManifest).rows).toHaveLength(79);
    expect(first.current.timeline.entries).toHaveLength(79);
  });

  it("preserves every source row's offset and label key", () => {
    const row = z.object({ key: z.string(), offset_ms: z.number() }),
      manifest = z.object({ rows: z.array(row) }).parse(parse(sourceManifest));
    expect(
      session
        .create(e3n)
        .timeline.entries.map((entry) => ({ key: entry.id, offset_ms: entry.offsetMs })),
    ).toEqual(manifest.rows);
    expect(
      session
        .create(e3n)
        .timeline.entries.filter((entry) => entry.id === "maelstrom")
        .map((entry) => entry.durationMs),
    ).toEqual([30_000, 30_000]);
  });

  it("uses Korean source names independently of display language", () => {
    const korean = inputs.map((event) => {
        if (event.line === undefined) {
          return event;
        }
        return { ...event, line: event.line.replaceAll("Leviathan", "리바이어선") };
      }),
      result = replay.run(e3n, korean, { logLanguage: "ko" });
    expect(result.frames.map((frame) => frame.alerts.map((alert) => alert.messageKey))).toEqual(
      fixture.events.map((event) => event.expected),
    );
    expect(result.current.timeline.originMs).toBe(519_200);
    expect(
      replay.run(e3n, korean, { logLanguage: "en" }).current.timeline.originMs,
    ).toBeUndefined();
  });

  it.each(["reset", "sourceLost", "zone"] as const)(
    "cancels both delayed wave alerts on %s",
    (boundary) => {
      const prefix = inputs.filter((event) => event.elapsedMs <= 30_000),
        started = replay.run(e3n, prefix).current;
      let event: unknown = { elapsedMs: 31_000, kind: boundary, sequence: 16 };
      if (boundary === "zone") {
        event = {
          elapsedMs: 31_000,
          kind: "log",
          line: "[12:00:00.000] Territory 01:123:Other",
          sequence: 16,
        };
      }
      const cancelled = session.step(started, event),
        later = session.step(cancelled, { elapsedMs: 50_000, kind: "tick", sequence: 17 });
      expect(cancelled.cleared).toBe(true);
      expect(later.alerts).toEqual([]);
      expect(later.pending).toEqual([]);
      expect(later.timeline.originMs).toBeUndefined();
    },
  );

  it("rejects malformed recognized input without mutating the prior session", () => {
    const started = replay.run(
      e3n,
      inputs.filter((event) => event.elapsedMs <= 30_000),
    ).current;
    expect(() =>
      session.step(started, {
        elapsedMs: 31_000,
        kind: "log",
        line: "20|broken",
        sequence: 16,
      }),
    ).toThrow(/Invalid supported/);
    expect(started.pending.map((alert) => alert.messageKey)).toEqual(["lookForWave", "knockback"]);
  });

  it("rejects duplicate/out-of-order delivery and treats a gap as source loss", () => {
    const sourceId = "e3n-fixture",
      initial = inputAdapter.create(e3n, sourceId),
      event = { ...inputs[0], imported: false, sourceId },
      entered = inputAdapter.step(initial, event).state;
    expect(() => inputAdapter.step(entered, event)).toThrow(/sequence/);
    expect(() =>
      inputAdapter.step(entered, { elapsedMs: 0, kind: "tick", sequence: 0, sourceId }),
    ).toThrow();
    const gap = inputAdapter.step(entered, { elapsedMs: 1, kind: "tick", sequence: 3, sourceId });
    expect(gap.outcome).toBe("discontinuity");
    expect(gap.state.session.zoneId).toBeUndefined();
  });
});
