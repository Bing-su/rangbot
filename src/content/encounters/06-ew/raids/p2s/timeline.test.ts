import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p2s.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const combat = { inGameCombat: "1", isGameEntering: "1" };
const opening = { id: "6833", source: "Hippokampos" };

function nextEvent(frame: ReturnType<typeof advance>) {
  return timelineRuntime.project(frame, { horizonMs: 10000, maxRows: 20 }).rows[0];
}

it("retains the source schedule including hidden correction windows", () => {
  const { rows, diagnostics } = parseTimeline({ path: "p2s.txt", source });
  expect(diagnostics).toEqual([]);
  const [fight] = document.phases;
  if (fight === undefined) {
    throw new Error("Missing P2S fight");
  }
  scheduleMatches(
    rows.filter((row) => row.kind === "event").filter((row) => row.jump?.target !== 0),
    fight,
    0,
  );
});

it("corrects the clock until the opening cast window closes", () => {
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", combat);
  expect(pull.running).toBe(true);
  const corrected = advance(pull, 25999, "StartsUsing", opening);
  expect(nextEvent(corrected)).toMatchObject({
    eventId: "fight/main/murky-depths-160",
    remainingMs: 5000,
  });
  const tooLate = advance(pull, 26000, "StartsUsing", opening);
  expect(nextEvent(tooLate)).toMatchObject({
    eventId: "fight/main/doubled-impact-263",
    remainingMs: 300,
  });
});

it("stops the clock on a wipe and restarts the opening on the next pull", () => {
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", combat);
  const wipe = advance(pull, 8000, "ActorControl", { command: "4000000F" });
  expect(wipe.running).toBe(false);
  expect(nextEvent(wipe)).toBeUndefined();
  const retry = advance(wipe, 9000, "InCombat", combat);
  expect(retry.running).toBe(true);
  expect(timelineRuntime.project(retry, { horizonMs: 17000, maxRows: 20 }).rows[0]).toMatchObject({
    eventId: "fight/main/murky-depths-160",
    remainingMs: 16000,
  });
});
