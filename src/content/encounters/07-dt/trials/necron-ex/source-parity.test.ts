import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import upstream from "$project/tests/fixtures/cactbot/necron-ex.txt?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const parsed = parseTimeline({ path: "necron-ex.txt", source: upstream });
const rows = parsed.rows.filter((row) => row.kind === "event");
const { phases } = timelineDocument.read(authored);
type Sync = (typeof phases)[number]["events"][number]["syncs"][number];

function signal(sync: Sync) {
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

function sourceSignal(row: TimelineEvent, base: number) {
  if (
    row.signal === undefined ||
    row.signal.kind === "ActorControl" ||
    row.signal.kind === "AddedCombatant" ||
    row.atMs === 1000000
  ) {
    return [];
  }
  return [
    {
      ...row.signal,
      atMs: row.atMs - base,
      beforeMs: row.beforeMs,
      afterMs: row.afterMs,
      fields: Object.fromEntries(
        Object.entries(row.signal.fields).map(([key, values]) => [
          key,
          key === "id" ? values.flatMap((value) => value.split("|")) : values,
        ]),
      ),
    },
  ];
}

it.each([
  ["opening", 0, 400000],
  ["solo-dps", 400000, 600000],
  ["solo-healer", 600000, 800000],
  ["solo-tank", 800000, 1000000],
  ["specters", 1000000, Infinity],
])("preserves the source schedule and sync windows in %s", (step, base, end) => {
  expect(parsed.diagnostics).toEqual([]);
  const phase = phases.find((candidate) => candidate.id === "fight/" + step);
  if (phase === undefined) {
    throw new Error("Missing step " + step);
  }
  const source = rows.filter((row) => row.atMs >= base && row.atMs < end);
  expect(
    phase.events.map(({ name, atMs, durationMs, syncs }) => ({
      name,
      atMs,
      durationMs,
      syncs: syncs.map(signal),
    })),
  ).toEqual(
    source
      .filter(({ visible }) => visible)
      .map((row) => ({
        name: row.name,
        atMs: row.atMs - base,
        durationMs: row.durationMs,
        syncs: sourceSignal(row, base),
      })),
  );
  expect(phase.syncs.map(({ signal: sync }) => signal(sync))).toEqual(
    source.filter(({ visible }) => !visible).flatMap((row) => sourceSignal(row, base)),
  );
});
