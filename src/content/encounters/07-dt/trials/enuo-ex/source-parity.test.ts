import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/enuo-ex.txt?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const parsed = parseTimeline({ path: "enuo-ex.txt", source });
const events = parsed.rows.filter((row) => row.kind === "event");
const { phases } = timelineDocument.read(authored);
type AuthoredSignal = (typeof phases)[number]["events"][number]["syncs"][number];

function authoredSignal({ kind, fields, atMs, beforeMs, afterMs }: AuthoredSignal) {
  return {
    kind,
    fields: Object.fromEntries(Object.entries(fields).map(([name, field]) => [name, field.values])),
    atMs,
    beforeMs,
    afterMs,
  };
}

function sourceSignals(row: TimelineEvent, origin: number) {
  if (
    row.signal === undefined ||
    row.signal.kind === "MapEffect" ||
    row.signal.kind === "ActorControl"
  ) {
    return [];
  }
  return [
    {
      ...row.signal,
      atMs: row.atMs - origin,
      beforeMs: row.beforeMs,
      afterMs: row.afterMs,
    },
  ];
}

it.each([
  ["opening", 0, 300000],
  ["beacon", 300000, 302500],
  ["beacon-repeat", 302500, 317500],
  ["portal", 486200, 507900],
  ["second", 507900, Infinity],
])("preserves visible events and ordinary sync windows in %s", (step, origin, end) => {
  expect(parsed.diagnostics).toEqual([]);
  const phase = phases.find(({ id }) => id === "fight/" + step);
  if (phase === undefined) {
    throw new Error("Missing step " + step);
  }
  const rows = events.filter((row) => row.atMs >= origin && row.atMs < end);
  expect(
    phase.events.map(({ name, atMs, durationMs, syncs }) => ({
      name,
      atMs,
      durationMs,
      syncs: syncs.map(authoredSignal),
    })),
  ).toEqual(
    rows
      .filter(({ visible }) => visible)
      .map((row) => ({
        name: row.name,
        atMs: row.atMs - origin,
        durationMs: row.durationMs,
        syncs: sourceSignals(row, origin),
      })),
  );
  expect(phase.syncs.map(({ signal }) => authoredSignal(signal))).toEqual(
    rows.filter(({ visible }) => !visible).flatMap((row) => sourceSignals(row, origin)),
  );
});
