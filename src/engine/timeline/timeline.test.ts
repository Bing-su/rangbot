// Literal times make synchronization and ordering visible.
import { describe, expect, it, vi } from "vite-plus/test";

import { timeline } from "./timeline";

vi.setConfig({ testTimeout: 5000 });

describe("timeline", () => {
  it("keeps duration entries visible until the active interval ends", () => {
    const initial = timeline.create([{ durationMs: 10_000, id: "cast", offsetMs: 10_000 }]),
      synced = timeline.synchronize(initial, 0, 0);
    expect(timeline.upcoming(synced, 9999, 1)).toEqual([{ id: "cast", remainingMs: 1 }]);
    expect(timeline.upcoming(synced, 10_000, 1)).toEqual([
      { active: true, id: "cast", progress: 0, remainingMs: 10_000 },
    ]);
    expect(timeline.upcoming(synced, 15_000, 1)).toEqual([
      { active: true, id: "cast", progress: 0.5, remainingMs: 5000 },
    ]);
    expect(timeline.upcoming(synced, 20_001, 1)).toEqual([]);
    expect(() => timeline.create([{ durationMs: 0, id: "cast", offsetMs: 1 }])).toThrow(
      "Too small: expected number to be >0",
    );
  });
  it("synchronizes against an anchor and orders remaining entries", () => {
    const initial = timeline.create([
        { id: "later", offsetMs: 9000 },
        { id: "anchor", offsetMs: 5000 },
        { id: "same-time", offsetMs: 9000 },
      ]),
      synced = timeline.synchronize(initial, 5000, 12_000);

    expect(timeline.upcoming(initial, 12_000, 5)).toStrictEqual([]);
    expect(timeline.upcoming(synced, 13_000, 2)).toStrictEqual([
      { id: "later", remainingMs: 3000 },
      { id: "same-time", remainingMs: 3000 },
    ]);
    expect(timeline.upcoming(synced, 16_000, 5)).toStrictEqual([
      { id: "later", remainingMs: 0 },
      { id: "same-time", remainingMs: 0 },
    ]);
    expect(timeline.upcoming(timeline.reset(synced), 16_000, 5)).toStrictEqual([]);
  });

  it("rejects malformed entries and invalid clock values", () => {
    const empty = timeline.create([]);
    expect(() => timeline.create([{ id: "", offsetMs: 1 }])).toThrow(
      "Too small: expected string to have >=1 characters",
    );
    expect(() => timeline.synchronize(empty, -1, 0)).toThrow(
      "Too small: expected number to be >=0",
    );
    expect(() => timeline.synchronize(empty, 0.2, 1)).toThrow(
      "Invalid input: expected int, received number",
    );
    expect(() => timeline.upcoming(empty, Number.NaN, 1)).toThrow(
      "Invalid input: expected number, received NaN",
    );
    expect(() => timeline.upcoming(empty, 0, 1.5)).toThrow(
      "Invalid input: expected int, received number",
    );
  });

  it("preserves precision at the safe integer clock limit", () => {
    const initial = timeline.create([{ id: "next", offsetMs: 2 }]),
      synced = timeline.synchronize(initial, 0, Number.MAX_SAFE_INTEGER);
    expect(timeline.upcoming(synced, Number.MAX_SAFE_INTEGER, 1)).toStrictEqual([
      { id: "next", remainingMs: 2 },
    ]);
    expect(() => timeline.upcoming(synced, 0, 1)).toThrow(/safe integer/);
  });

  it("owns input data across synchronized states", () => {
    const entries = [{ id: "next", offsetMs: 1000 }],
      initial = timeline.create(entries),
      synced = timeline.synchronize(initial, 0, 0);
    entries[0] = { id: "changed", offsetMs: 0 };
    expect(timeline.upcoming(synced, 0, 1)).toStrictEqual([{ id: "next", remainingMs: 1000 }]);
    expect(initial.originMs).toBeUndefined();
  });
});
