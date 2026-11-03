// Test the actual viewport budget rather than a fixed mechanic count.
import { describe, expect, it, vi } from "vite-plus/test";

import { timelineLayout } from "./timeline-layout";

vi.setConfig({ testTimeout: 5000 });

const row = { label: "Mechanic", remaining: "+4.0" },
  rows = Array.from({ length: 30 }, () => row);

describe("compact timeline layout", () => {
  it("keeps countdown fill on one scale and reverses active duration progress", () => {
    expect(timelineLayout.fraction({ ...row, remainingMs: 30_000 })).toBe(0.5);
    expect(timelineLayout.fraction({ ...row, remainingMs: 90_000 })).toBe(1);
    expect(timelineLayout.fraction({ ...row, remainingMs: -1 })).toBe(0);
    expect(timelineLayout.fraction({ ...row, progress: 0.75 })).toBe(0.25);
    expect(timelineLayout.fraction(row)).toBeUndefined();
  });

  it("shows the nearest rows that fit rather than always showing 22", () => {
    expect(
      timelineLayout.fit({ afterMerge: [], alternatives: [], entries: rows, width: 256 }).entries,
    ).toHaveLength(13);
    const short = timelineLayout.fit({
      afterMerge: [],
      alternatives: [],
      entries: rows.slice(0, 2),
      width: 256,
    });
    expect(short.entries).toHaveLength(2);
  });

  it("fits two alternative lanes, stacks three or more, and adapts to a narrow panel", () => {
    const option = { entries: rows, label: "Alternative" },
      two = timelineLayout.fit({
        afterMerge: rows,
        alternatives: [option, option],
        entries: rows.slice(0, 2),
        width: 340,
      }),
      three = timelineLayout.fit({
        afterMerge: rows,
        alternatives: [option, option, option],
        entries: rows.slice(0, 2),
        width: 340,
      }),
      narrow = timelineLayout.fit({
        afterMerge: [],
        alternatives: [option, option],
        entries: [],
        width: 220,
      });
    expect(two.columns).toBe(2);
    expect(two.alternatives[0]?.entries.length).toBeGreaterThan(
      three.alternatives[0]?.entries.length ?? 0,
    );
    expect(three.columns).toBe(1);
    expect(three.alternatives).toHaveLength(3);
    expect(narrow.columns).toBe(1);
    expect(rows).toHaveLength(30);
  });
});
