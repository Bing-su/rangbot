import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p11s.txt?raw";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

it("retains the independent source rows and synchronization windows", { timeout: 5000 }, () => {
  const { rows, diagnostics } = parseTimeline({ path: "p11s.txt", source });
  expect(diagnostics).toEqual([]);
  const [main] = timelineDocument.read(authored).phases;
  if (main === undefined) {
    throw new Error("Missing P11S opening");
  }
  scheduleMatches(
    rows.filter((row) => row.kind === "event").filter(({ jump }) => jump === undefined),
    main,
    0,
  );
});
