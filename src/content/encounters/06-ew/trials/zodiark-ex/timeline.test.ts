import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/zodiark-ex.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const combat = { inGameCombat: "1", isGameEntering: "1" };
const boss = "Zodiark";
const addsResolveAtMs = 214400;
const addsSuccess = { id: "67E9", source: boss };
const addsFailure = { id: "67E8", source: boss };

function forecast(frame: ReturnType<typeof timelineRuntime.create>) {
  return timelineRuntime
    .project(frame, { horizonMs: 12000, maxRows: 8 })
    .rows.map(({ eventId, remainingMs }) => ({ eventId, remainingMs }));
}

it("retains the source rows and sync windows", () => {
  const { rows, diagnostics } = parseTimeline({ path: "zodiark-ex.txt", source });
  expect(diagnostics).toEqual([]);
  const [main] = document.phases;
  if (main === undefined) {
    throw new Error("Missing Zodiark Extreme timeline");
  }
  scheduleMatches(
    rows.filter((row) => row.kind === "event").filter((row) => row.jump?.target !== 0),
    main,
    0,
  );
});

it("keeps the opening forecast and stops it on the source wipe signal", () => {
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", combat);
  expect(pull.phaseId).toBe("fight/main");
  expect(forecast(pull)).toContainEqual({
    eventId: "fight/main/kokytos-108",
    remainingMs: 10800,
  });
  const wiped = advance(pull, 5000, "ActorControl", { command: "4000000F" });
  expect(wiped.running).toBe(false);
  expect(forecast(wiped)).toEqual([]);
});

it("advances to the successful adds clock only on the success observation", () => {
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", combat);
  const failed = advance(pull, addsResolveAtMs, "Ability", addsFailure);
  expect(forecast(failed)).toContainEqual({
    eventId: "fight/main/apomnemoneumata-2259",
    remainingMs: 11500,
  });
  const cleared = advance(pull, addsResolveAtMs, "Ability", addsSuccess);
  expect(cleared.phaseId).toBe("fight/main");
  expect(forecast(cleared)).toEqual([
    { eventId: "fight/main/apomnemoneumata-3259", remainingMs: 11500 },
  ]);
});

it("uses the unique successful adds observation to recover after a missed pull", () => {
  const waiting = timelineRuntime.create(document);
  expect(advance(waiting, addsResolveAtMs, "Ability", addsFailure).running).toBe(false);
  const recovered = advance(waiting, addsResolveAtMs, "Ability", addsSuccess);
  expect(recovered.phaseId).toBe("fight/main");
  expect(forecast(recovered)).toEqual([
    { eventId: "fight/main/apomnemoneumata-3259", remainingMs: 11500 },
  ]);
});
