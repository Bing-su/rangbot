import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import upstream from "$project/tests/fixtures/cactbot/queen-eternal.txt?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const parsed = parseTimeline({ path: "queen-eternal.txt", source: upstream });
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

// These signal rows become control entries instead of ordinary syncs.
const replacedSyncs = new Set([241000, 400000, 581300, 900000, 931800]);
const clocks = [
  ["queen/opening", 0, 248100, undefined],
  ["queen/opening", 248100, 308600, 0],
  ["queen/castellation", 400000, 581300, undefined],
  ["queen/first-authority", 581300, 691900, undefined],
  ["queen/authority-hold", 691900, 802000, 0],
  ["queen/second-authority", 900000, 931800, undefined],
  ["queen/finale", 931800, 1068600, undefined],
  ["queen/finale", 1068600, 1134400, 0],
] as const;

it.each(clocks)("preserves %s local rows and sync windows", (owner, base, end, loopIndex) => {
  const source = rows.filter((row) => row.atMs >= base && row.atMs < end);
  const step = document.phases.find((candidate) => candidate.id === owner);
  const phase = loopIndex === undefined ? step : step?.loops[loopIndex];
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

it("accounts for source display rows and the three hold or repeat boundaries", () => {
  expect(parsed.diagnostics).toEqual([]);
  expect(rows.filter((row) => row.visible)).toHaveLength(114);
  expect(definitions.filter((event) => event.visible)).toHaveLength(112);
  expect(rows.filter((row) => row.jump?.kind === "forcejump").map(({ atMs }) => atMs)).toEqual([
    308600, 802000, 1134400,
  ]);
  expect(
    document.phases.flatMap(({ loops }) => loops).map(({ startMs, everyMs }) => [startMs, everyMs]),
  ).toEqual([
    [248100, 60500],
    [0, 110100],
    [136800, 65800],
  ]);
});
