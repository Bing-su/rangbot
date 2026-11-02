// These checkpoints correspond to the approved KDL-based design.
import { describe, expect, it } from "vite-plus/test";

import preview from "./preview";

describe("Hydaelyn display fixture", () => {
  it("shows both alternatives without inventing countdowns", () => {
    const frame = preview.frame(20_000);
    expect(frame.confirmed.map((event) => event.remainingMs)).toEqual([6100, 15_600]);
    expect(frame.alternatives).toHaveLength(2);
    expect(frame.alternatives[0]?.entries[0]).toEqual({
      id: "holy-first-highest-holy-1",
      relativeMs: 0,
    });
  });

  it("collapses the choice and moves the same countdowns as time advances", () => {
    expect(
      preview.frame(45_800, "highest-holy-first").confirmed.map((event) => event.remainingMs),
    ).toEqual([3000, 10_600, 20_800, 29_900, 39_100, 43_100, 51_300]);
    expect(preview.frame(46_800, "highest-holy-first").confirmed[0]?.remainingMs).toBe(2000);
    expect(preview.frame(45_800, "anthelion-first").alternatives).toEqual([]);
  });

  it("cancels the selected path when the example explicitly observes a merge", () => {
    const frame = preview.frame(108_300, "highest-holy-first", true);
    expect(frame.afterMerge).toEqual([]);
    expect(frame.confirmed.map((event) => event.remainingMs)).toEqual([
      8300, 17_500, 21_500, 23_600,
    ]);
    expect(() => preview.frame(0, "invalid")).toThrow();
    expect(() => preview.frame(0, undefined, true)).toThrow();
  });
});
