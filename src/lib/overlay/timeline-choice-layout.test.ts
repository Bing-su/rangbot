import { expect, it, vi } from "vite-plus/test";

import type { TimelineOption } from "./overlay-frame";
import { prepareTimelineChoice, timelineChoiceLayout } from "./timeline-choice-layout";

vi.setConfig({ testTimeout: 5000 });
function layout(
  options: readonly TimelineOption[],
  space: Parameters<typeof prepareTimelineChoice>[1] & { top: number; maximumHeight: number },
) {
  return timelineChoiceLayout(
    prepareTimelineChoice(options, space),
    space.top,
    space.maximumHeight - 8 - space.top,
    space,
  );
}

function candidates(count: number): TimelineOption[] {
  return Array.from({ length: count }, (_, option) => ({
    label: `Path ${option}`,
    actions: [0, 1, 2, 3].map((row) => ({
      kind: "event",
      label: `Path ${option} attack ${row}`,
      remaining: "",
    })),
    omitted: 0,
  }));
}
it("does not paint over preceding rows when no space remains", () => {
  const result = layout(candidates(1), {
    top: 110,
    width: 320,
    maximumHeight: 120,
    stride: 28,
    minimumWidth: () => 240,
    stackedHeight: () => 28,
  });
  expect(result.rows).toEqual([]);
});
const entries = candidates(4);
const space = {
  top: 70,
  width: 320,
  maximumHeight: 440,
  stride: 28,
  minimumWidth: () => 240,
  stackedHeight: () => 28,
};

it("never trades two visible paths for one wrapped path as the window grows", () => {
  const options = candidates(3);
  const visible = (available: number) =>
    layout(options, {
      ...space,
      maximumHeight: space.top + 8 + available,
      stackedHeight: ({ label }) => (label.startsWith("Path 0") ? 100 : 28),
    })
      .rows.filter(({ entry }) => entry.kind === "event")
      .map(({ entry }) => entry.label);
  for (const height of [100, 121, 122, 221]) {
    expect(visible(height)).toEqual(["Path 1 attack 0", "Path 2 attack 0"]);
  }
  expect(visible(222)).toEqual(["Path 0 attack 0", "Path 1 attack 0", "Path 2 attack 0"]);
});
it.each([
  [320, 1],
  [640, 2],
  [750, 3],
  [1100, 4],
])("fits four equally deep paths at %d pixels", (width, columns) => {
  const result = layout(entries, { ...space, width });
  const headers = result.rows.filter((row) => row.entry.kind === "option");
  expect(headers).toHaveLength(4);
  expect(new Set(headers.map((row) => row.left)).size).toBe(columns);
  expect(result.rows.every((row) => row.top + row.height <= 432)).toBe(true);
  const counts = [0, 1, 2, 3].map(
    (option) =>
      result.rows.filter(
        (row) => row.entry.kind === "event" && row.entry.label.startsWith(`Path ${option} attack`),
      ).length,
  );
  expect(new Set(counts).size).toBe(1);
  expect(counts[0]).toBeGreaterThan(0);
  expect(headers.every((row) => row.entry.label.includes("(+"))).toBe((counts[0] ?? 0) < 4);
});

it("reports whole lanes omitted by a very short surface", () => {
  const result = layout(entries, { ...space, maximumHeight: 120 });
  expect(result.hidden).toBe(4);
  expect(result.rows).toEqual([]);
});

it.each([
  [3, 320, 1],
  [6, 640, 2],
])("keeps the first action on all %d paths in a 240px-tall window", (count, width, cols) => {
  const { rows } = layout(candidates(count), { ...space, width, maximumHeight: 240 });
  const actions = rows.filter(({ entry }) => entry.kind === "event");
  expect(actions.map(({ entry }) => entry.label)).toEqual(
    Array.from({ length: count }, (_, option) => `Path ${option} attack 0`),
  );
  expect(new Set(actions.map(({ left }) => left)).size).toBe(cols);
  expect(rows.every((row) => row.top + row.height <= 232)).toBe(true);
});

it("uses two columns for short first actions at 320px and omits deeper rows that do not fit", () => {
  const { rows } = layout(candidates(3), {
    ...space,
    minimumWidth: (entry) =>
      entry.kind === "option" || entry.label.endsWith("attack 0") ? 154 : 190,
  });
  const actions = rows.filter(({ entry }) => entry.kind === "event");
  expect(actions.map(({ left, top }) => [left, top])).toEqual([
    [0, 92],
    [160, 92],
    [0, 142],
  ]);
  expect(
    rows.filter(({ entry }) => entry.kind === "option").map(({ entry }) => entry.label),
  ).toEqual(["Path 0 (+3)", "Path 1 (+3)", "Path 2 (+3)"]);
});

it("shows whole bands before reporting the remaining paths", () => {
  const { rows, hidden } = layout(candidates(8), {
    ...space,
    width: 640,
    maximumHeight: 240,
  });
  expect(rows.filter(({ entry }) => entry.kind === "event")).toHaveLength(6);
  expect(hidden).toBe(2);
  expect(rows.every((row) => row.top + row.height <= 232)).toBe(true);
});

it("adds the projection's omitted events to the lane count", () => {
  const { rows } = layout(
    candidates(1).map((option) => Object.assign(option, { omitted: 5 })),
    space,
  );
  expect(rows[0]?.entry.label).toBe("Path 0 (+5)");
  expect(rows.filter(({ entry }) => entry.kind === "event")).toHaveLength(4);
});

it.each([false, true])(
  "retains the short candidate when an oversized candidate comes first or last (%s)",
  (reverse) => {
    const options = candidates(2);
    if (reverse) {
      options.reverse();
    }
    const result = layout(options, {
      ...space,
      maximumHeight: 128,
      stackedHeight: ({ label }) => (label.startsWith("Path 0") ? 70 : 28),
    });
    expect(result.rows.map(({ entry }) => entry.label)).toEqual(["Path 1 (+3)", "Path 1 attack 0"]);
    expect(result.hidden).toBe(1);
  },
);

it.each([0, 1, 2])(
  "fits both short candidates beside each other with a tall candidate at index %d",
  (index) => {
    const options = candidates(3);
    const long = `Path ${index}`;
    const result = layout(options, {
      ...space,
      width: 400,
      maximumHeight: 128,
      minimumWidth: ({ label }) => (label.startsWith(long) ? 450 : 130),
      stackedHeight: ({ label }) => (label.startsWith(long) ? 70 : 28),
    });
    const actions = result.rows.filter(({ entry }) => entry.kind === "event");
    expect(actions.map(({ entry }) => entry.label)).toEqual(
      options.filter(({ label }) => label !== long).map(({ label }) => `${label} attack 0`),
    );
    expect(actions.map(({ left, top }) => [left, top])).toEqual([
      [0, 92],
      [200, 92],
    ]);
    expect(result.hidden).toBe(1);
  },
);
