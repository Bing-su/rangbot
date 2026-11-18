import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/futures_rewritten.txt?raw";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const { phases } = timelineDocument.read(authored);
const { rows, diagnostics } = parseTimeline({ path: "futures_rewritten.txt", source });
const events = rows.filter((row): row is TimelineEvent => row.kind === "event");
// These source clock resets are authored as separate entry signals.
const entries = new Set([0, 200000, 488800, 686300, 956000, 1034800]);
const phasesInSource = [
  ["p1", 0, 200000],
  ["p2", 200000, 392400],
  ["intermission", 392400, 488800],
  ["p3", 488800, 686300],
  ["p4", 686300, 956000],
  ["cutscene", 956000, 1034800],
  ["p5", 1034800, Infinity],
] as const;

it.each(phasesInSource)(
  "preserves %s events and within-phase synchronization",
  (id, from, until) => {
    expect(diagnostics).toEqual([]);
    const step = phases.find((phase) => phase.id === id + "/fight");
    if (step === undefined) {
      throw new Error("Missing phase " + id);
    }
    scheduleMatches(
      events.filter(
        ({ atMs, visible }) => atMs >= from && atMs < until && (visible || !entries.has(atMs)),
      ),
      step,
      from,
    );
  },
);
