import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p4s.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);

it("retains both Hesperos schedules with the second boss's virtual origin rebased", () => {
  const parsed = parseTimeline({ path: "p4s.txt", source });
  expect(parsed.diagnostics).toEqual([]);
  const events = parsed.rows.filter((row) => row.kind === "event");
  const [main, acts] = document.phases;
  if (main === undefined || acts === undefined) {
    throw new Error("Missing Hesperos schedule");
  }
  scheduleMatches(
    events.filter((row) => row.jump?.target !== 0 && row.atMs < 1000000),
    main,
    0,
  );
  scheduleMatches(
    events.filter((row) => row.atMs >= 1000000),
    acts,
    1000000,
  );
});

it("moves from the door boss into the second fight on Searing Stream's cast", () => {
  const run = timelineRuntime.create(document);
  const pull = advance(run, 0, "InCombat", { inGameCombat: "1", isGameEntering: "1" });
  expect(pull.phaseId).toBe("fight/main");
  const second = advance(pull, 450000, "StartsUsing", { id: "6A2D", source: "Hesperos" });
  expect(second.phaseId).toBe("fight/acts");
  const upcoming = timelineRuntime.project(second, { horizonMs: 10000, maxRows: 10 });
  expect(upcoming.rows).toContainEqual(
    expect.objectContaining({
      eventId: "fight/acts/searing-stream-10160",
      remainingMs: 5000,
    }),
  );
});
