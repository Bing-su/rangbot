import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p3s.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const pull = () =>
  advance(timelineRuntime.create(document), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });
const undeath = { id: "66D6", source: "Phoinix" };

function upcoming(frame: ReturnType<typeof pull>) {
  const events = timelinePlan.byId(document);
  return timelineRuntime
    .project(frame, { horizonMs: 12000, maxRows: 16 })
    .rows.map(({ eventId, remainingMs }) => [events.get(eventId)?.name, remainingMs]);
}

it("preserves visible rows, durations, and ordinary sync windows from the pinned source", () => {
  const original = parseTimeline({ path: "p3s.txt", source });
  const step = document.phases.find(({ id }) => id === "fight/main");
  if (step === undefined) {
    throw new Error("Missing P3S timeline step");
  }
  expect(original.diagnostics).toEqual([]);
  const rows = original.rows.filter((row) => row.kind === "event");
  scheduleMatches(
    rows.filter(({ jump }) => jump?.target !== 0),
    step,
    0,
  );
});

it("uses the first and second Flames of Undeath to skip to the correct add schedule", () => {
  const first = advance(pull(), 225000, "Ability", undeath);
  expect(upcoming(first)).toContainEqual(["Blazing Rain", 300]);
  expect(upcoming(first)).toContainEqual(["Joint Pyre", 3300]);
  const second = advance(first, 279000, "Ability", undeath);
  expect(upcoming(second)).toContainEqual(["--targetable--", 2000]);
  expect(upcoming(second)).not.toContainEqual(expect.arrayContaining(["Joint Pyre"]));
});

it("opens the second Flames of Undeath sync one second after the first clock position", () => {
  const first = advance(pull(), 225000, "Ability", undeath);
  const beforeSecond = advance(first, 225999, "Ability", undeath);
  expect(upcoming(beforeSecond)).toContainEqual(["Joint Pyre", 2301]);
  const second = advance(beforeSecond, 226000, "Ability", undeath);
  expect(upcoming(second)).toContainEqual(["--targetable--", 2000]);
});

it.each([true, false])(
  "uses the Dead Rebirth cast clock without the add changes (pull observed %s)",
  (hasPull) => {
    const frame = hasPull ? pull() : timelineRuntime.create(document);
    const rebirth = { id: "66E4", source: "Phoinix" };
    const recovered = advance(frame, 290000, "StartsUsing", rebirth);
    expect(recovered.phaseId).toBe("fight/main");
    expect(upcoming(recovered)).toEqual([["Dead Rebirth", 10000]]);
  },
);
