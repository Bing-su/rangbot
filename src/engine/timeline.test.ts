/* oxlint-disable no-magic-numbers -- Literal times make synchronization and ordering visible. */
import { describe, expect, it } from "vite-plus/test";

import timeline from "./timeline";

describe("timeline", () => {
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
    expect(() => timeline.create([{ id: "", offsetMs: 1 }])).toThrow();
    expect(() => timeline.synchronize(empty, -1, 0)).toThrow();
    expect(() => timeline.synchronize(empty, 0.2, 1)).toThrow();
    expect(() => timeline.upcoming(empty, Number.NaN, 1)).toThrow();
    expect(() => timeline.upcoming(empty, 0, 1.5)).toThrow();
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
