import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/yuweyawata.txt?raw";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const parsed = parseTimeline({ path: "yuweyawata.txt", source });
const events = parsed.rows.filter((row) => row.kind === "event");
const { phases } = timelineDocument.read(authored);

it.each([
  ["zaghnal/arena", 1000000, 1116200, 1193900],
  ["kanilokka/arena", 2000000, 2106900, 2174000],
  ["lunipyati/crater-carve", 3500000, 3525100, 3599900],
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
  ["lunipyati/opening", 3000000, 3032700],
  ["lunipyati/opening/order/leaping-earth-first", 3100000, 3161900],
  ["lunipyati/opening/order/boulder-dance-first", 3300000, 3366900],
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
