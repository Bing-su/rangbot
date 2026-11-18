import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/worqor-zormor.txt?raw";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const parsed = parseTimeline({ path: "worqor-zormor.txt", source });
const events = parsed.rows.filter((row) => row.kind === "event");
const { phases } = timelineDocument.read(authored);

it.each([
  ["ryoqor/arena", 1000000, 1110900, 1211000],
  ["kahderyor/arena", 2000000, 2130600, 2226200],
  ["gurfurlur/arena", 3500000, 3565400, 3683300],
])("retains %s rows, sync windows and loop boundary", (boss, origin, loopStart, loopEnd) => {
  expect(parsed.diagnostics).toEqual([]);
  const phase = phases.find(({ id }) => id === boss);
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

it.each([
  ["gurfurlur/opening", 3000000, 3019800],
  ["gurfurlur/opening/tiles/fire-first", 3119800, 3167700],
  ["gurfurlur/opening/tiles/water-first", 3219800, 3268600],
])("retains %s rows between route transitions", (owner, origin, end) => {
  const phase = phases.find(({ id }) => id === owner);
  expect(phase).toBeDefined();
  if (phase === undefined) {
    throw new Error("Missing schedule for " + owner);
  }
  scheduleMatches(
    events.filter(({ atMs }) => atMs > origin && atMs < end),
    phase,
    origin,
  );
});
