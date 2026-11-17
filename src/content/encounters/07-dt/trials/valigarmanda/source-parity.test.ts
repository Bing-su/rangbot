import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import upstream from "$project/tests/fixtures/cactbot/valigarmanda.txt?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const parsed = parseTimeline({ path: "valigarmanda.txt", source: upstream });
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

// Transition controls carry these source syncs across clock boundaries.
const replacedSyncs = new Set([108400, 1800000, 1872500, 2108700, 2607200]);
const clocks = [
  ["opening/main", 0, 200000],
  ["opening/storm-ice", 508400, 800000],
  ["opening/ice-storm", 1008400, 1300000],
  ["intermission/beacons", 1595800, 1609900],
  ["intermission/aftermath", 1800000, 1900000],
  ["reprise/storm-first", 2000000, 2108700],
  ["reprise/ice-second", 2108700, 2252400],
  ["reprise/ice-first", 2500000, 2607200],
  ["reprise/storm-second", 2607200, 2752200],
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

it("accounts for every visible row, including six Cry hits represented by one repeated row", () => {
  const cry = rows.filter((row) => row.atMs >= 1609900 && row.atMs <= 1639900);
  const loop = document.phases.find(({ id }) => id === "intermission/beacons")?.loops[0];
  expect(parsed.diagnostics).toEqual([]);
  expect(rows.filter((row) => row.visible)).toHaveLength(107);
  expect(definitions.filter((event) => event.visible)).toHaveLength(102);
  expect(cry.map((row) => row.atMs - 1595800)).toEqual([14100, 20100, 26100, 32100, 38100, 44100]);
  expect(loop).toMatchObject({ startMs: 14100, everyMs: 6000 });
  expect(loop?.events[0]?.syncs.map(signature)).toEqual(
    cry.slice(0, 1).flatMap((row) => sourceSync(row, 1609900)),
  );
});
