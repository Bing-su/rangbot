import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import upstream from "$project/tests/fixtures/cactbot/tsukuyomi-un.txt?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const parsed = parseTimeline({ path: "tsukuyomi-un.txt", source: upstream });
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

// These source rows become transfers between clocks, or are the selector on the preceding step.
const replacedSyncs = new Set([200000, 500000, 800000, 1000000, 1114100, 1362200]);
const clocks = [
  ["opening/main", 0, 21900],
  ["opening/main/nightfall/lead-first", 200000, 300000],
  ["opening/main/nightfall/steel-first", 500000, 600000],
  ["adds/waves", 800000, 1000000],
  ["adds/zenos", 1000000, 1100000],
  ["moon/crescent", 1114100, 1362200],
  ["final/rotation", 1362200, 1588400],
  ["final/enrage", 1588400, 1595400],
  ["final/lunacy-loop", 1595400, 1605400],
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
      .filter((row) => !row.visible && !replacedSyncs.has(row.atMs) && row.atMs !== 1588400)
      .flatMap((row) => sourceSync(row, base)),
  );
});

it("accounts for all source display rows through previews and the shared loop boundary", () => {
  const visible = rows.filter((row) => row.visible);
  const previews = visible.filter((row) => row.atMs >= 21900 && row.atMs < 200000);
  const boundary = visible.filter((row) => row.jump?.kind === "forcejump");
  expect(parsed.diagnostics).toEqual([]);
  expect(previews).toHaveLength(5);
  expect(boundary).toMatchObject([{ atMs: 1605400, name: "Lunacy", beforeMs: 500, afterMs: 500 }]);
  expect(definitions).toHaveLength(visible.length - previews.length - boundary.length);
});
