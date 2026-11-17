import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import upstream from "$project/tests/fixtures/cactbot/shinryu-un.txt?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const parsed = parseTimeline({ path: "shinryu-un.txt", source: upstream });
const rows = parsed.rows.filter((row) => row.kind === "event");
const document = timelineDocument.read(authored);
const definitions = timelinePlan.definitions(document);

type Sync = (typeof definitions)[number]["syncs"][number];

function signature(sync: Sync) {
  return {
    kind: sync.kind,
    atMs: sync.atMs,
    beforeMs: sync.beforeMs,
    afterMs: sync.afterMs,
    fields: Object.fromEntries(
      Object.entries(sync.fields).map(([key, field]) => [key, field.values]),
    ),
  };
}

function sourceSync(row: TimelineEvent, base: number) {
  if (row.signal === undefined) {
    return [];
  }
  return [{ ...row.signal, atMs: row.atMs - base, beforeMs: row.beforeMs, afterMs: row.afterMs }];
}

// These three syncs advance the schedule to a new clock.
const replacedSyncs = new Set([500000, 800000, 1046000]);
const clocks = [
  ["fight/elements", 0, 500000],
  ["fight/adds", 500000, 800000],
  ["fight/tail", 800000, 1046000],
  ["fight/wings", 1046000, 1200000],
] as const;

it.each(clocks)("preserves %s local rows and sync windows", (owner, base, end) => {
  const source = rows.filter((row) => row.atMs >= base && row.atMs < end);
  const phase = document.phases.find((candidate) => candidate.id === owner);
  if (phase === undefined) {
    throw new Error("Missing step " + owner);
  }
  expect(
    phase.events.map((event) => ({
      name: event.name,
      atMs: event.atMs,
      durationMs: event.durationMs,
      syncs: event.syncs.map(signature),
    })),
  ).toEqual(
    source
      .filter((row) => row.visible)
      .map((row) => ({
        name: row.name,
        atMs: row.atMs - base,
        durationMs: row.durationMs,
        syncs: replacedSyncs.has(row.atMs) ? [] : sourceSync(row, base),
      })),
  );
  expect(phase.syncs.map(({ signal }) => signature(signal))).toEqual(
    source
      .filter((row) => !row.visible && !replacedSyncs.has(row.atMs))
      .flatMap((row) => sourceSync(row, base)),
  );
});

it("covers every visible row in the pinned source", () => {
  expect(parsed.diagnostics).toEqual([]);
  expect(rows.filter((row) => row.visible)).toHaveLength(83);
  expect(definitions.filter((event) => event.visible)).toHaveLength(83);
});
