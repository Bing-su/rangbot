import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import sourceTimeline from "$project/tests/fixtures/cactbot/r9s.txt?raw";
import { authoredSignal } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import authoredTimeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authoredTimeline);
const definitions = timelinePlan.definitions(document);
const parsed = parseTimeline({ path: "r9s.txt", source: sourceTimeline });
const sourceRows = parsed.rows.filter((row) => row.kind === "event");

const clocks = [
  ["fight/opening", 0, 1, 407099],
  ["fight/opening/ultrasonic-order/spread", 507100, 507101, 515000],
  ["fight/opening/ultrasonic-order/amp", 607100, 607101, 615000],
  ["fight/second-cell", 521100, 521100, 523900],
  ["fight/second-cell/ultrasonic-order/spread", 729400, 729401, 737300],
  ["fight/second-cell/ultrasonic-order/amp", 829400, 829401, 837300],
  ["fight/ending", 842400, 838401, 1002300],
] as const;

it.each(clocks)(
  "preserves every actual source row, duration and exact sync in %s",
  (stepId, base, start, end) => {
    expect(parsed.diagnostics).toEqual([]);
    const expected = sourceRows
      .filter((row) => row.visible && row.atMs >= start && row.atMs <= end)
      .map((row) => ({
        name: row.name,
        atMs: row.atMs - base,
        durationMs: row.durationMs,
        syncs:
          row.signal === undefined
            ? []
            : [
                {
                  ...row.signal,
                  atMs: row.atMs - base,
                  beforeMs: row.beforeMs,
                  afterMs: row.afterMs,
                },
              ],
      }));
    const prefix = `${stepId}/`;
    const owned = definitions.filter(
      (event) => event.id.startsWith(prefix) && !event.id.slice(prefix.length).includes("/"),
    );
    expect(
      owned.map((event) => ({
        name: event.name,
        atMs: event.atMs,
        durationMs: event.durationMs,
        syncs: event.syncs.map(authoredSignal),
      })),
    ).toEqual(expected);
  },
);

it("preserves hidden syncs on each actual clock and omits source preview copies", () => {
  expect(definitions).toHaveLength(135);
  expect(sourceRows.filter((row) => row.visible)).toHaveLength(167);
  for (const [stepId, base, start, end] of clocks) {
    const expected = sourceRows
      .filter(
        (row) =>
          !row.visible &&
          row.signal !== undefined &&
          !row.jump &&
          row.atMs >= start &&
          row.atMs <= end,
      )
      .map((row) => ({
        kind: row.signal?.kind,
        fields: row.signal?.fields,
        atMs: row.atMs - base,
        beforeMs: row.beforeMs,
        afterMs: row.afterMs,
      }));
    expect(
      document.phases
        .find((phase) => phase.id === stepId)
        ?.syncs.map(({ signal }) => authoredSignal(signal)),
    ).toEqual(expected);
  }
  expect(definitions.some((event) => event.name.includes("?"))).toBe(false);
});
