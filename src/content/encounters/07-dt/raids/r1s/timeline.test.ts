import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/r1s.txt?raw";
import { authoredSignal } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);
const parsed = parseTimeline({ path: "r1s.txt", source });
const rows = parsed.rows.filter((row) => row.kind === "event");
const sourceSync = (row: (typeof rows)[number]) => ({
  ...row.signal,
  atMs: row.atMs,
  beforeMs: row.beforeMs,
  afterMs: row.afterMs,
});
const offsetSignature = (signal: Parameters<typeof authoredSignal>[0], offset: number) => ({
  ...authoredSignal(signal),
  atMs: (signal.atMs ?? 0) + offset,
});

it.each([
  { id: "fight/opening", start: 0, end: 318600 },
  { id: "fight/cleaves-first", start: 318600, end: 369700 },
  { id: "fight/baits-first", start: 400000, end: 458000 },
  { id: "fight/second-mouser", start: 500000, end: Infinity },
])("preserves source rows, durations and sync windows in $id", ({ id, start, end }) => {
  expect(parsed.diagnostics).toEqual([]);
  const phase = document.phases.find((candidate) => candidate.id === id);
  if (phase === undefined) {
    throw new Error(`Missing phase ${id}`);
  }
  const section = rows.filter(
    (row) => row.atMs >= start && row.atMs < end && row.jump === undefined,
  );
  expect(
    phase.events.map((event) => ({
      name: event.name,
      atMs: event.atMs + start,
      durationMs: event.durationMs,
      syncs: event.syncs.map((signal) => offsetSignature(signal, start)),
    })),
  ).toEqual(
    section
      .filter((row) => row.visible)
      .map((row) => ({
        name: row.name,
        atMs: row.atMs,
        durationMs: row.durationMs,
        syncs: row.signal === undefined ? [] : [sourceSync(row)],
      })),
  );
  // Source section-start signals are step entries, rather than internal resynchronizations.
  expect(phase.syncs.map(({ signal }) => offsetSignature(signal, start))).toEqual(
    section.filter((row) => !row.visible && row.atMs !== start).map(sourceSync),
  );
});

it("merges both source Bloody Scratch jumps into one second-Mouser event", () => {
  const destination = rows.find((row) => row.atMs === 500000);
  expect(destination?.name).toBe("Bloody Scratch");
  for (const atMs of [369700, 458000]) {
    const terminal = rows.find((row) => row.atMs === atMs);
    expect(terminal?.jump).toEqual({ kind: "forcejump", target: "tiles2" });
    expect(terminal?.signal).toEqual(destination?.signal);
  }
});
