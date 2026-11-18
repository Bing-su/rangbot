import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/mistwake.txt?raw";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const parsed = parseTimeline({ path: "mistwake.txt", source });
const events = parsed.rows.filter((row) => row.kind === "event");
const { phases } = timelineDocument.read(authored);

it.each([
  ["catoblepas", 1000000, 1124000, 1211600],
  ["amdusias", 2000000, 2068800, 2154200],
  ["griffin", 3000000, 3161900, 3250800],
])("retains %s rows, sync windows and loop boundary", (boss, origin, loopStart, loopEnd) => {
  expect(parsed.diagnostics).toEqual([]);
  const phase = phases.find(({ id }) => id === boss + "/arena");
  const loop = phase?.loops[0];
  if (phase === undefined || loop === undefined) {
    throw new Error("Missing arena or loop for " + boss);
  }
  scheduleMatches(
    events.filter(({ atMs }) => atMs > origin && atMs < loopStart),
    phase,
    origin,
  );
  scheduleMatches(
    events.filter(({ atMs }) => atMs >= loopStart && atMs < loopEnd),
    loop,
    loopStart,
  );
  expect(loop).toMatchObject({ startMs: loopStart - origin, everyMs: loopEnd - loopStart });
});
