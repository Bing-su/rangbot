/* oxlint-disable no-magic-numbers -- Fixed sequences and times make loss and replay behavior explicit. */
import { describe, expect, it } from "vite-plus/test";

import wireFixture from "../../tests/fixtures/ordered-input.json";
import example from "./fixtures/example";
import adapter from "./input-adapter";
import session from "./session";

const zone = "01|2026-10-30T12:00:00.1234567+09:00|123|Example|0123456789abcdef",
  cast =
    "20|2026-10-30T12:00:01.1234567+09:00|40000001|Boss|ABCD|Attack|E0000000||1.50|0|0|0|0|0123456789abcdef";

describe("ordered input adapter", () => {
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
    expect(live.state.session.pending).toStrictEqual([]);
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
        dueMs: 1200,
        instruction: { column: 2, kind: "arenaGrid3x3", north: "top", row: 0 },
        messageKey: "move",
      },
    ]);
  });

  it("clears state and discards the first input after a sequence gap", () => {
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
      gap = adapter.step(synced.state, {
        elapsedMs: 200,
        imported: false,
        kind: "log",
        line: zone,
        sequence: 4,
        sourceId: "act-1",
      }),
      castWithoutZone = adapter.step(gap.state, {
        elapsedMs: 300,
        imported: false,
        kind: "log",
        line: cast,
        sequence: 5,
        sourceId: "act-1",
      }),
      reentered = adapter.step(castWithoutZone.state, {
        elapsedMs: 400,
        imported: false,
        kind: "log",
        line: zone,
        sequence: 6,
        sourceId: "act-1",
      }),
      recovered = adapter.step(reentered.state, {
        elapsedMs: 500,
        imported: false,
        kind: "log",
        line: cast,
        sequence: 7,
        sourceId: "act-1",
      });
    expect(gap.outcome).toBe("discontinuity");
    expect(gap.state.session.zoneId).toBeUndefined();
    expect(gap.state.session.pending).toStrictEqual([]);
    expect(session.upcoming(castWithoutZone.state.session, 3)).toStrictEqual([]);
    expect(session.upcoming(recovered.state.session, 3)[0]).toStrictEqual({
      id: "incoming",
      remainingMs: 10_000,
    });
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
    expect(reset.state.session.pending).toStrictEqual([]);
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
    ).toThrow();
    expect(state.session.sequence).toBe(1);
  });
});
