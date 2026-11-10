import { expect, it, vi } from "vite-plus/test";

import type { OverlayFrame } from "./overlay-frame";
import { timelineChoiceLayout } from "./timeline-choice-layout";

vi.setConfig({ testTimeout: 5000 });
it("does not paint over preceding rows when no space remains", () => {
  const result = timelineChoiceLayout(
    [{ kind: "choice", label: "Path", remaining: "" }],
    110,
    320,
    120,
    28,
  );
  expect(result.rows).toEqual([]);
});
const entries: OverlayFrame["timeline"][number][] = [];
for (const option of [0, 1, 2, 3]) {
  entries.push({
    kind: "choice",
    group: String(option),
    choiceId: "dodge",
    label: `Path ${option}`,
    remaining: "",
  });
  for (const row of [0, 1, 2, 3]) {
    entries.push({
      kind: "event",
      group: String(option),
      choiceId: "dodge",
      label: `Attack ${row}`,
      remaining: "",
    });
  }
}
it.each([
  [320, 1],
  [640, 2],
  [1100, 4],
])("fits four equally deep paths at %d pixels", (width, columns) => {
  const result = timelineChoiceLayout(entries, 70, width, 440, 28);
  const headers = result.rows.filter((row) => row.entry.kind === "choice");
  expect(headers).toHaveLength(4);
  expect(new Set(headers.map((row) => row.left)).size).toBe(columns);
  expect(result.rows.every((row) => row.top + row.height <= 432)).toBe(true);
  const counts = [0, 1, 2, 3].map(
    (option) =>
      result.rows.filter((row) => row.entry.kind === "event" && row.entry.group === String(option))
        .length,
  );
  expect(new Set(counts).size).toBe(1);
  expect(counts[0]).toBeGreaterThan(0);
  expect(headers.every((row) => row.entry.label.includes("(+"))).toBe((counts[0] ?? 0) < 4);
});

it("reports whole lanes omitted by a very short surface", () => {
  const result = timelineChoiceLayout(entries, 70, 320, 120, 28);
  expect(result.rows.at(-1)?.entry).toMatchObject({ kind: "truncated", label: "… (+4)" });
  expect(result.rows.every((row) => row.top + row.height <= 112)).toBe(true);
});
