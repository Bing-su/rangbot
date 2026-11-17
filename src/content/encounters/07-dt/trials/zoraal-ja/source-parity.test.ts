import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import upstream from "$project/tests/fixtures/cactbot/zoraal-ja.txt?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const parsed = parseTimeline({ path: "zoraal-ja.txt", source: upstream });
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

// The phase-start observations enter a new clock; the loop endings re-use the opening row.
const replacedSyncs = new Set([293000, 391300]);
const clocks = [
  ["fight/duel", 0, 144500, undefined],
  ["fight/duel", 144500, 180400, 0],
  ["fight/intermission", 293000, 391300, undefined],
  ["fight/platforms", 391300, 602300, undefined],
  ["fight/platforms", 602300, 789700, 0],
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

it("represents each of the two forced jumps with the next occurrence of the loop opening", () => {
  expect(parsed.diagnostics).toEqual([]);
  expect(rows.filter((row) => row.visible)).toHaveLength(79);
  expect(definitions.filter((event) => event.visible)).toHaveLength(77);
  expect(rows.filter((row) => row.jump?.kind === "forcejump").map(({ atMs }) => atMs)).toEqual([
    180400, 789700,
  ]);
  expect(
    document.phases.flatMap(({ loops }) => loops).map(({ startMs, everyMs }) => [startMs, everyMs]),
  ).toEqual([
    [144500, 35900],
    [211000, 187400],
  ]);
});
