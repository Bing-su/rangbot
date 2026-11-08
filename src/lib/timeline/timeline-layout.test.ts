// Test the actual viewport budget rather than a fixed mechanic count.
import { array, assert, integer, property, record } from "fast-check";
import { describe, expect, it, vi } from "vite-plus/test";

import { timelineLayout } from "./timeline-layout";

vi.setConfig({ testTimeout: 5000 });

const row = { label: "Mechanic", remaining: "+4.0" },
  entries = (length: number, group: string) =>
    Array.from({ length }, (_, index) => ({ ...row, label: `${group}-${index}` })),
  rows = entries(30, "Mechanic");

describe("compact timeline layout", () => {
  it("fits generated lanes within the viewport while preserving row prefixes and input data", () => {
    const count = integer({ min: 0, max: 40 });
    assert(
      property(
        record({
          common: count,
          merged: count,
          branches: array(count, { maxLength: 16 }),
          width: integer({ min: 0, max: 900 }),
        }),
        (sizes) => {
          const input = {
              entries: entries(sizes.common, "common"),
              afterMerge: entries(sizes.merged, "merged"),
              alternatives: sizes.branches.map((length, index) => ({
                label: `lane-${index}`,
                entries: entries(length, `lane-${index}`),
              })),
              width: sizes.width,
            },
            before = structuredClone(input),
            fitted = timelineLayout.fit(input),
            laneDepths = fitted.alternatives.map((option) => option.entries.length),
            branchRows =
              fitted.columns === 2
                ? Math.max(0, ...laneDepths)
                : laneDepths.reduce((total, depth) => total + depth, 0),
            headers = Number(input.alternatives.length > 0) + Number(input.afterMerge.length > 0),
            usedHeight =
              8 +
              headers * 18 +
              (fitted.entries.length + fitted.afterMerge.length + branchRows) *
                timelineLayout.rowStride;
          expect(usedHeight).toBeLessThanOrEqual(timelineLayout.maximumHeight);
          expect(fitted.entries).toEqual(input.entries.slice(0, fitted.entries.length));
          expect(fitted.entries.length > 0).toBe(input.entries.length > 0);
          expect(fitted.afterMerge).toEqual(input.afterMerge.slice(0, fitted.afterMerge.length));
          expect(fitted.alternatives.map((option) => option.label)).toEqual(
            input.alternatives.slice(0, fitted.alternatives.length).map((option) => option.label),
          );
          for (const [index, option] of fitted.alternatives.entries()) {
            expect(option.entries).toEqual(
              input.alternatives[index]?.entries.slice(0, option.entries.length),
            );
          }
          expect(input).toEqual(before);
        },
      ),
      {
        numRuns: 100,
        examples: [
          [{ common: 40, merged: 40, branches: [40, 40], width: 300 }],
          [{ common: 40, merged: 40, branches: Array<number>(16).fill(40), width: 299 }],
        ],
      },
    );
  });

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
        width: 300,
      }),
      three = timelineLayout.fit({
        afterMerge: rows,
        alternatives: [option, option, option],
        entries: rows.slice(0, 2),
        width: 300,
      }),
      narrow = timelineLayout.fit({
        afterMerge: [],
        alternatives: [option, option],
        entries: [],
        width: 299,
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
