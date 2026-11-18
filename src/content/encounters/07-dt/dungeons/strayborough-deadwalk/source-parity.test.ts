import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/strayborough-deadwalk.txt?raw";
import { repeatingStepMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const parsed = parseTimeline({ path: "strayborough-deadwalk.txt", source });
const events = parsed.rows.filter((row) => row.kind === "event");
const { phases } = timelineDocument.read(authored);

it.each([
  ["leonogg", 1000000, 1103400, 1182700],
  ["jack", 2000000, 2074800, 2150500],
  ["traumerei", 3000000, 3062400, 3185200],
])(
  "retains %s's rows and distinct first and repeated entry windows",
  (boss, origin, start, end) => {
    expect(parsed.diagnostics).toEqual([]);
    repeatingStepMatches(events, phases, {
      opening: boss + "/opening",
      rotation: boss + "/rotation",
      origin,
      start,
      end,
    });
  },
);
