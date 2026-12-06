import wireFixture from "$project/tests/fixtures/ordered-input.json";
import playerSnapshotFixture from "$project/tests/fixtures/player-snapshot.json";
import positionQueryFixture from "$project/tests/fixtures/position-query-input.json";
import { example } from "$project/tests/fixtures/synthetic-example/encounter";
import zoneSnapshotFixture from "$project/tests/fixtures/zone-snapshot.json";
import { session } from "$src/engine/session/session";
import { assert, integer, property, record } from "fast-check";
// Fixed sequences and times make loss and replay behavior explicit.
import { describe, expect, it, vi } from "vite-plus/test";

import { inputAdapter as adapter } from "./input-adapter";
import { inputProtocol } from "./input-protocol";

vi.setConfig({ testTimeout: 5000 });

const zone = "01|2026-10-30T12:00:00.1234567+09:00|123|Example|0123456789abcdef",
  cast =
    "20|2026-10-30T12:00:01.1234567+09:00|40000001|Boss|ABCD|Attack|E0000000||1.50|0|0|0|0|0123456789abcdef";

describe("ordered input adapter", () => {
  it("accepts the repository player fixture produced by the C# host", () => {
    const observed = adapter.step(adapter.create(example, "act-1"), playerSnapshotFixture);
    expect(observed.state.session.playerId).toBe("10000001");
    expect(observed.state.session.job).toBe(23);
    expect(observed.state.session.world.actorJobs?.records["10000001"]?.observation?.source).toBe(
      "repository",
    );
  });
  it.each([
    { playerId: "00000000" },
    { playerId: "E0000000" },
    { playerId: "invalid" },
    { job: -1 },
    { job: 256 },
    { playerName: 1 },
  ])("rejects invalid repository player data %s", (invalid) => {
    expect(() =>
      adapter.step(adapter.create(example, "act-1"), { ...playerSnapshotFixture, ...invalid }),
    ).toThrow(/playerId|playerName|job/);
  });
  it("accepts a shared distance reply without an unsolicited alert", () => {
    const result = adapter.step(adapter.create(example, "act-1"), positionQueryFixture);
    expect(result.state.session.alerts).toEqual([]);
    expect(result.state.session.sequence).toBe(1);
  });
  it("accepts the same initial-zone wire fixture produced by the C# host", () => {
    const entered = adapter.step(adapter.create(example, "act-1"), zoneSnapshotFixture);
    expect(entered.state.session.zoneId).toBe("86");
  });
  it("preserves the wire territory spelling and normalizes it in both session entry points", () => {
    const snapshot = { elapsedMs: 0, kind: "zoneSnapshot", sequence: 1, zoneId: "0000ab" };
    const wire = inputProtocol.parse({ ...snapshot, sourceId: "act-1" });
    const direct = session.step(session.create(example), snapshot);
    const ordered = adapter.step(adapter.create(example, "act-1"), wire);
    expect(wire).toMatchObject({ zoneId: "0000ab" });
    expect(ordered.input).toMatchObject({ zoneId: "0000AB" });
    expect(direct.zoneId).toBe("AB");
    expect(ordered.state.session.zoneId).toBe("AB");
  });
  it("ignores an initial snapshot that arrives after input loss or a zone record", () => {
    const first = adapter.step(adapter.create(example, "act-1"), {
        elapsedMs: 0,
        kind: "tick",
        sequence: 1,
        sourceId: "act-1",
      }),
      gap = adapter.step(first.state, {
        elapsedMs: 1,
        kind: "tick",
        sequence: 3,
        sourceId: "act-1",
      }),
      stale = adapter.step(gap.state, {
        elapsedMs: 2,
        kind: "zoneSnapshot",
        sequence: 4,
        sourceId: "act-1",
        zoneId: "123",
      }),
      recovered = adapter.step(stale.state, {
        elapsedMs: 3,
        imported: false,
        kind: "log",
        line: zone,
        sequence: 5,
        sourceId: "act-1",
      }),
      obsolete = adapter.step(recovered.state, {
        elapsedMs: 4,
        kind: "zoneSnapshot",
        sequence: 6,
        sourceId: "act-1",
        zoneId: "86",
      });
    expect(stale.state.session.zoneId).toBeUndefined();
    expect(obsolete.state.session.zoneId).toBe("123");
  });
  it("selects a zone from an ordered snapshot and rejects one after a gap", () => {
    const entered = adapter.step(adapter.create({ ...example, zoneId: "000123" }, "act-1"), {
        elapsedMs: 0,
        kind: "zoneSnapshot",
        sequence: 1,
        sourceId: "act-1",
        zoneId: "000123",
      }),
      active = adapter.step(entered.state, {
        elapsedMs: 100,
        imported: false,
        kind: "log",
        line: cast,
        sequence: 2,
        sourceId: "act-1",
      }),
      repeated = adapter.step(active.state, {
        elapsedMs: 101,
        imported: false,
        kind: "log",
        line: zone.replace("|123|", "|000123|"),
        sequence: 3,
        sourceId: "act-1",
      }),
      gap = adapter.step(repeated.state, {
        elapsedMs: 102,
        kind: "zoneSnapshot",
        sequence: 5,
        sourceId: "act-1",
        zoneId: "123",
      });
    expect(entered.state.session.zoneId).toBe("123");
    expect(active.state.session.structured?.frame.clocks[0]?.originMs).toBe(100);
    expect(repeated.state.session.structured?.frame.clocks[0]?.originMs).toBe(100);
    expect(gap.outcome).toBe("discontinuity");
    expect(gap.state.session.zoneId).toBeUndefined();
    expect(() =>
      adapter.step(entered.state, {
        elapsedMs: 1,
        kind: "zoneSnapshot",
        sequence: 2,
        sourceId: "act-1",
        zoneId: "0",
      }),
    ).toThrow("Invalid input");
  });
  it("accepts the same wire fixture used by the C# host checks", () => {
    const first = adapter.step(adapter.create(example, "act-1"), wireFixture[0]),
      second = adapter.step(first.state, wireFixture[1]),
      lost = adapter.step(second.state, wireFixture[2]);
    expect(first.state.session.zoneId).toBe("123");
    expect(lost.state.session.zoneId).toBeUndefined();
    expect(lost.state.session.sequence).toBe(3);
  });

  it("does not use an imported zone to select a live encounter", () => {
    const imported = adapter.step(adapter.create(example, "act-1"), {
        elapsedMs: 0,
        imported: true,
        kind: "log",
        line: zone,
        sequence: 1,
        sourceId: "act-1",
      }),
      live = adapter.step(imported.state, {
        elapsedMs: 100,
        imported: false,
        kind: "log",
        line: cast,
        sequence: 2,
        sourceId: "act-1",
      });
    expect(live.state.session.zoneId).toBeUndefined();
    expect(live.state.session.logRuleTasks).toStrictEqual([]);
  });

  it("skips imported casts while processing live logs on the same clock", () => {
    const initial = adapter.create(example, "act-1"),
      entered = adapter.step(initial, {
        elapsedMs: 0,
        imported: false,
        kind: "log",
        line: zone,
        sequence: 1,
        sourceId: "act-1",
      }),
      imported = adapter.step(entered.state, {
        elapsedMs: 100,
        imported: true,
        kind: "log",
        line: cast,
        sequence: 2,
        sourceId: "act-1",
      }),
      live = adapter.step(imported.state, {
        elapsedMs: 200,
        imported: false,
        kind: "log",
        line: cast,
        sequence: 3,
        sourceId: "act-1",
      }),
      due = adapter.step(live.state, {
        elapsedMs: 1200,
        imported: true,
        kind: "log",
        line: cast,
        sequence: 4,
        sourceId: "act-1",
      });
    expect(imported.outcome).toBe("skippedImport");
    expect(session.upcoming(imported.state.session, 3)).toStrictEqual([]);
    expect(due.outcome).toBe("skippedImport");
    expect(due.state.session.alerts).toStrictEqual([
      {
        scope: "encounter",
        dueMs: 1200,
        instruction: example.encounterLogRules[0].alert.instruction,
        messageKey: "move",
      },
    ]);
  });

  it("clears state and discards the first input after a sequence gap", () => {
    assert(
      property(
        record({
          firstSequence: integer({ min: 0, max: 1_000_000 }),
          sequenceGap: integer({ min: 2, max: 64 }),
          lossMs: integer({ min: 100, max: 1099 }),
        }),
        ({ firstSequence, sequenceGap, lossMs }) => {
          const entered = adapter.step(adapter.create(example, "act-1"), {
              elapsedMs: 0,
              imported: false,
              kind: "log",
              line: zone,
              sequence: firstSequence,
              sourceId: "act-1",
            }),
            synced = adapter.step(entered.state, {
              elapsedMs: 100,
              imported: false,
              kind: "log",
              line: cast,
              sequence: firstSequence + 1,
              sourceId: "act-1",
            }),
            gap = adapter.step(synced.state, {
              elapsedMs: lossMs,
              imported: false,
              kind: "log",
              line: zone,
              sequence: firstSequence + 1 + sequenceGap,
              sourceId: "act-1",
            }),
            castWithoutZone = adapter.step(gap.state, {
              elapsedMs: lossMs + 1000,
              imported: false,
              kind: "log",
              line: cast,
              sequence: firstSequence + 2 + sequenceGap,
              sourceId: "act-1",
            }),
            reentered = adapter.step(castWithoutZone.state, {
              elapsedMs: lossMs + 1001,
              imported: false,
              kind: "log",
              line: zone,
              sequence: firstSequence + 3 + sequenceGap,
              sourceId: "act-1",
            }),
            recovered = adapter.step(reentered.state, {
              elapsedMs: lossMs + 1002,
              imported: false,
              kind: "log",
              line: cast,
              sequence: firstSequence + 4 + sequenceGap,
              sourceId: "act-1",
            });
          expect(gap.outcome).toBe("discontinuity");
          expect(gap.state.session.zoneId).toBeUndefined();
          expect(gap.state.session.logRuleTasks).toStrictEqual([]);
          expect(castWithoutZone.state.session.alerts).toStrictEqual([]);
          expect(session.upcoming(castWithoutZone.state.session, 3)).toStrictEqual([]);
          expect(session.upcoming(recovered.state.session, 3)[0]).toStrictEqual({
            id: "incoming",
            remainingMs: 10_000,
          });
        },
      ),
      { numRuns: 100, examples: [[{ firstSequence: 1, sequenceGap: 2, lossMs: 200 }]] },
    );
  });

  it("handles explicit source loss and reset without guessing the zone", () => {
    const entered = adapter.step(adapter.create(example, "act-1"), {
        elapsedMs: 0,
        imported: false,
        kind: "log",
        line: zone,
        sequence: 1,
        sourceId: "act-1",
      }),
      synced = adapter.step(entered.state, {
        elapsedMs: 100,
        imported: false,
        kind: "log",
        line: cast,
        sequence: 2,
        sourceId: "act-1",
      }),
      reset = adapter.step(synced.state, {
        elapsedMs: 200,
        kind: "reset",
        sequence: 3,
        sourceId: "act-1",
      }),
      lost = adapter.step(reset.state, {
        elapsedMs: 300,
        kind: "sourceLost",
        sequence: 4,
        sourceId: "act-1",
      });
    expect(reset.state.session.zoneId).toBe("123");
    expect(reset.state.session.logRuleTasks).toStrictEqual([]);
    expect(lost.state.session.zoneId).toBeUndefined();
  });

  it("rejects wrong sources, invalid messages and reordered inputs without changing state", () => {
    const { state } = adapter.step(adapter.create(example, "act-1"), {
      elapsedMs: 0,
      imported: false,
      kind: "log",
      line: zone,
      sequence: 1,
      sourceId: "act-1",
    });
    expect(() =>
      adapter.step(state, { elapsedMs: 1, kind: "tick", sequence: 2, sourceId: "act-2" }),
    ).toThrow(/source/);
    expect(() =>
      adapter.step(state, { elapsedMs: 1, kind: "tick", sequence: 1, sourceId: "act-1" }),
    ).toThrow(/order/);
    expect(() =>
      adapter.step(state, {
        elapsedMs: 1,
        imported: "yes",
        kind: "log",
        line: cast,
        sequence: 2,
        sourceId: "act-1",
      }),
    ).toThrow("Invalid input: expected boolean, received string");
    expect(state.session.sequence).toBe(1);
  });
});
