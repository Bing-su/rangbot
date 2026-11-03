import { replay } from "$src/engine/replay";
import { session } from "$src/engine/session/session";
// Test both sides of an asymmetric execution window and a repeated alert.
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const time = "2026-11-02T12:00:00.000+09:00",
  execution = (id: string, index = 0) =>
    [
      "21",
      time,
      "40000001",
      "Boss",
      id,
      "Action",
      "10000001",
      "Player",
      ...Array<string>(36).fill("0"),
      "ABCD",
      String(index),
      "2",
      "00",
      "",
      "01",
      id,
      id,
      "0.600",
      "8D5A",
      "0123456789abcdef",
    ].join("|"),
  encounter = {
    abilityResyncs: [{ abilityId: "BBBB", offsetMs: 10_000, windowAfterMs: 2000, windowMs: 1000 }],
    entries: [{ id: "later", offsetMs: 20_000 }],
    syncAbilityExecutionId: "AAAA",
    syncOffsetMs: 1000,
    zoneId: "123",
  },
  start = (definition: unknown = encounter) =>
    replay.run(definition, [
      { elapsedMs: 0, kind: "zoneSnapshot", sequence: 1, zoneId: "123" },
      { elapsedMs: 1000, kind: "log", line: execution("AAAA"), sequence: 2 },
    ]).current;

describe("execution synchronization", () => {
  it.each([
    [8999, 0],
    [9000, -1000],
    [12_000, 2000],
    [12_001, 0],
  ])("applies inclusive asymmetric windows at %ims", (elapsedMs, originMs) => {
    const updated = session.step(start(), {
      elapsedMs,
      kind: "log",
      line: execution("BBBB"),
      sequence: 3,
    });
    expect(updated.timeline.originMs).toBe(originMs);
  });

  it("ignores later action targets and rejects ambiguous synchronization", () => {
    const laterTarget = session.step(start(), {
        elapsedMs: 9000,
        kind: "log",
        line: execution("BBBB", 1),
        sequence: 3,
      }),
      ambiguous = start({
        ...encounter,
        abilityResyncs: [...encounter.abilityResyncs, ...encounter.abilityResyncs],
      });
    expect(laterTarget.timeline.originMs).toBe(0);
    expect(() =>
      session.step(ambiguous, {
        elapsedMs: 9000,
        kind: "log",
        line: execution("BBBB"),
        sequence: 3,
      }),
    ).toThrow(/Ambiguous/);
    expect(ambiguous.timeline.originMs).toBe(0);
  });

  it("rearms future timeline alerts after an execution jump", () => {
    const result = replay.run(
      {
        ...encounter,
        abilityResyncs: [{ abilityId: "BBBB", offsetMs: 10_000, targetMs: 2000, windowMs: 1000 }],
        entries: [{ id: "repeat", offsetMs: 3000 }],
        timelineTriggers: [{ beforeMs: 0, entryId: "repeat", messageKey: "repeat" }],
      },
      [
        { elapsedMs: 0, kind: "zoneSnapshot", sequence: 1, zoneId: "123" },
        { elapsedMs: 1000, kind: "log", line: execution("AAAA"), sequence: 2 },
        { elapsedMs: 3000, kind: "tick", sequence: 3 },
        { elapsedMs: 10_000, kind: "log", line: execution("BBBB"), sequence: 4 },
        { elapsedMs: 11_000, kind: "tick", sequence: 5 },
      ],
    );
    expect(result.frames.map((frame) => frame.alerts.map((alert) => alert.messageKey))).toEqual([
      [],
      [],
      ["repeat"],
      [],
      ["repeat"],
    ]);
  });
});
