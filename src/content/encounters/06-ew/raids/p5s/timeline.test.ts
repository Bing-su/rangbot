import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p5s.txt?raw";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

it("retains the source schedule and correction-only windows", { timeout: 5000 }, () => {
  const parsed = parseTimeline({ path: "p5s.txt", source });
  expect(parsed.diagnostics).toEqual([]);
  const [fight] = timelineDocument.read(authored).phases;
  if (fight === undefined) {
    throw new Error("Missing P5S schedule");
  }
  const rows = parsed.rows.filter((row) => row.kind === "event");
  scheduleMatches(
    rows.filter((row) => row.jump?.target !== 0),
    fight,
    0,
  );
});
