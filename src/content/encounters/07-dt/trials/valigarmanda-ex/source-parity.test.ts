import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import upstream from "$project/tests/fixtures/cactbot/valigarmanda-ex.txt?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const parsed = parseTimeline({ path: "valigarmanda-ex.txt", source: upstream });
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
  return [
    {
      ...row.signal,
      fields: Object.fromEntries(
        Object.entries(row.signal.fields).map(([key, values]) => [
          key,
          key === "id" ? values.flatMap((value) => value.split("|")) : values,
        ]),
      ),
      atMs: row.atMs - base,
      beforeMs: row.beforeMs,
      afterMs: row.afterMs,
    },
  ];
}

// Cast syncs with virtual gaps or the beacon exit become entries into separate clocks.
const replacedSyncs = new Set([1000000, 2000000, 3000000, 4000000]);
const clocks = [
  ["opening/fire", 0, 195000],
  ["intermission/beacons", 195000, 204200],
  ["intermission/tulidisaster", 1000000, 1100000],
  ["elements/storm", 2000000, 2200000],
  ["elements/ice", 3000000, 3200000],
  ["finale/wrath", 4000000, 4100000],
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
  const cry = rows.filter((row) => row.atMs >= 204200 && row.atMs <= 234200);
  const loop = document.phases.find(({ id }) => id === "intermission/beacons")?.loops[0];
  expect(parsed.diagnostics).toEqual([]);
  expect(rows.filter((row) => row.visible)).toHaveLength(86);
  expect(definitions.filter((event) => event.visible)).toHaveLength(81);
  expect(cry.map((row) => row.atMs - 195000)).toEqual([9200, 15200, 21200, 27200, 33200, 39200]);
  expect(loop).toMatchObject({ startMs: 9200, everyMs: 6000 });
  expect(loop?.events[0]?.syncs.map(signature)).toEqual(
    cry.slice(0, 1).flatMap((row) => sourceSync(row, 204200)),
  );
});
