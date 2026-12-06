import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/sephirot-un.txt?raw";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it } from "vite-plus/test";

import kdl from "./timeline.kdl?raw";

it("preserves the source schedules on the opening and final clocks", () => {
  const { rows, diagnostics } = parseTimeline({ path: "sephirot-un", source });
  expect(diagnostics).toEqual([]);
  const { phases } = timelineDocument.read(kdl);
  const opening = phases.find(({ id }) => id === "opening/sephirot");
  const final = phases.find(({ id }) => id === "final/sephirot");
  if (opening === undefined || final === undefined) {
    throw new Error("Missing Sephirot schedules");
  }

  const openingRows: TimelineEvent[] = [];
  const finalRows: TimelineEvent[] = [];
  for (const row of rows) {
    if (row.kind !== "event" || row.jump?.target === 0) {
      continue;
    }
    if (row.atMs < 500000) {
      openingRows.push(row.jump === undefined ? row : { ...row, signal: undefined });
    } else if (row.atMs >= 1000000) {
      finalRows.push(row.atMs === 1000000 ? { ...row, signal: undefined } : row);
    }
  }
  scheduleMatches(openingRows, opening, 0);
  scheduleMatches(finalRows, final, 1000000);
}, 5000);
