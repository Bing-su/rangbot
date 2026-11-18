import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/vanguard.txt?raw";
import {
  repeatingStepMatches,
  scheduleMatches,
} from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const parsed = parseTimeline({ path: "vanguard.txt", source });
const events = parsed.rows.filter((row) => row.kind === "event");
const { phases } = timelineDocument.read(authored);

it.each([
  ["commander/arena", 1000000, 1085000, 1158900],
  ["protector/arena", 2000000, 2138900, 2213300],
  ["zander/opening", 3000000, 3047600, 3104500],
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

it("preserves the transformed opening and its distinct repeat signal", () => {
  expect(parsed.diagnostics).toEqual([]);
  repeatingStepMatches(events, phases, {
    opening: "zander/transformed",
    rotation: "zander/transformed-rotation",
    origin: 3500000,
    start: 3546100,
    end: 3628300,
  });
});
