import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/r12n.txt?raw";
import { authoredSignal } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);
const parsed = parseTimeline({ path: "r12n.txt", source });
const rows = parsed.rows.filter((row) => row.kind === "event");
type Event = (typeof document.events)[number];
const sourceSync = (row: (typeof rows)[number]) => ({
  ...row.signal,
  atMs: row.atMs,
  beforeMs: row.beforeMs,
  afterMs: row.afterMs,
});
const offsetSignature = (signal: Event["syncs"][number], offset: number) => ({
  ...authoredSignal(signal),
  atMs: (signal.atMs ?? 0) + offset,
});
const eventSignature = (event: Event, offset: number) => ({
  name: event.name,
  atMs: event.atMs + offset,
  durationMs: event.durationMs,
  syncs: event.syncs.map((sync) => offsetSignature(sync, offset)),
});

it.each([
  { id: "p1/opening", start: 0, end: 349000 },
  { id: "p1/repeat", start: 158600, end: 349000 },
  { id: "p1/enrage", start: 500000, end: 563300 },
  { id: "p2/main", start: 1000000, end: 1061000 },
])("preserves source rows, durations and sync windows in $id", ({ id, start, end }) => {
  expect(parsed.diagnostics).toEqual([]);
  const phase = document.phases.find((candidate) => candidate.id === id);
  if (phase === undefined) {
    throw new Error(`Missing phase ${id}`);
  }
  const actual = phase.events
    .map((event) => eventSignature(event, start))
    .concat(
      phase.loops.flatMap((loop) =>
        loop.events.map((event) => eventSignature(event, start + loop.startMs)),
      ),
    );
  const expected = rows
    .filter((row) => row.visible && row.atMs >= start && row.atMs < end)
    .map((row) => ({
      name: row.name,
      atMs: row.atMs,
      durationMs: row.durationMs,
      syncs: row.signal === undefined ? [] : [sourceSync(row)],
    }));
  expect(actual).toEqual(expected);
  // Jump/transition signals are exercised through the runtime in encounter.test.ts.
  expect(phase.syncs.map(({ signal }) => offsetSignature(signal, start))).toEqual(
    rows
      .filter(
        (row) =>
          !row.visible &&
          row.jump === undefined &&
          row.signal?.kind !== "ActorControl" &&
          row.atMs >= start &&
          row.atMs < end,
      )
      .map(sourceSync),
  );
});
