import choiceInput from "$project/tests/fixtures/timeline-contract/choice-clock.json";
import choiceSource from "$project/tests/fixtures/timeline-contract/choice-clock.kdl?raw";
import rewindInput from "$project/tests/fixtures/timeline-contract/forecast-rewind.json";
import rewindSource from "$project/tests/fixtures/timeline-contract/forecast-rewind.kdl?raw";
import input from "$project/tests/fixtures/timeline-contract/phase-control.json";
import source from "$project/tests/fixtures/timeline-contract/phase-control.kdl?raw";
import deadlineInput from "$project/tests/fixtures/timeline-contract/transition-deadline.json";
import deadlineSource from "$project/tests/fixtures/timeline-contract/transition-deadline.kdl?raw";
import { expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
import { timelineInspection } from "./timeline-inspection";
import { replayTimelineRecording } from "./timeline-recording";
import { timelineRuntime } from "./timeline-runtime";

vi.setConfig({ testTimeout: 5000 });

it("keeps the shared timed-entry, late sync, source-list and cancellation contract", () => {
  let frame = timelineRuntime.create(timelineDocument.read(source));
  const events: { id: string; atMs: number }[] = [];
  for (const observation of input.observations) {
    frame = timelineRuntime.step(frame, {
      kind: "advance",
      atMs: observation.at_ms,
      signals: [{ kind: observation.type, fields: observation.fields }],
    });
    events.push(...frame.cues.map((cue) => ({ id: cue.eventId, atMs: cue.eventDueMs })));
  }
  expect(events).toEqual([
    { id: "first/main/first-hit", atMs: 2000 },
    { id: "second/main/second-zero", atMs: 5000 },
    { id: "root", atMs: 7000 },
    { id: "second/main/second-hit", atMs: 8500 },
  ]);
  expect(frame.running).toBe(false);
  expect(frame.scopes).toEqual([]);
});

it("forecasts a choice while its window is open at the parent join boundary", () => {
  const document = timelineDocument.read(choiceSource);
  const frame = replayTimelineRecording(document, choiceInput, 7100).frame;
  expect(
    timelineRuntime.project(frame, { horizonMs: 3000, maxRows: 10 }).alternatives,
  ).toContainEqual(
    expect.objectContaining({
      choiceAtMs: 5000,
      atMs: 7500,
      optionId: "fight/opening/route/late",
      state: "open",
      rows: [
        expect.objectContaining({ eventId: "fight/opening/route/late/hit", remainingMs: 1400 }),
      ],
    }),
  );
  expect(replayTimelineRecording(document, choiceInput, 7200).frame.phaseId).toBe(
    "fight/opening/route/late",
  );
});

it("restores past displays and preserves choice expiry across clock correction", () => {
  const document = timelineDocument.read(rewindSource);
  const rewound = replayTimelineRecording(document, rewindInput, 2000).frame;
  expect(
    timelineRuntime
      .project(rewound, { horizonMs: 8000, maxRows: 10 })
      .rows.map(({ eventId, remainingMs }) => [eventId, remainingMs]),
  ).toEqual([["fight/opening/displayed", 1000]]);
  const waiting = replayTimelineRecording(document, rewindInput, 3600).frame;
  expect(
    timelineRuntime
      .project(waiting, { horizonMs: 8000, maxRows: 10 })
      .alternatives.map(({ state }) => state),
  ).toEqual(["waiting", "unresolved", "waiting"]);
  expect(replayTimelineRecording(document, rewindInput, 4050).frame.phaseId).toBe("fight/opening");
  expect(replayTimelineRecording(document, rewindInput, 4100).frame.phaseId).toBe(
    "fight/opening/route/early",
  );
  expect(replayTimelineRecording(document, rewindInput).events).toEqual([
    { eventId: "fight/opening/displayed", atMs: 1000 },
    { eventId: "fight/opening/route/early/hit", atMs: 4100 },
    { eventId: "fight/opening/displayed", atMs: 6500 },
    { eventId: "fight/opening/route/early/hit", atMs: 7500 },
  ]);
});

it("uses authored order before enforcing the row limit and defers equal-time replay work", () => {
  const document = timelineDocument.read(deadlineSource);
  const frame = replayTimelineRecording(document, deadlineInput, 0).frame;
  expect(timelineRuntime.project(frame, { horizonMs: 3000, maxRows: 1 }).rows).toMatchObject([
    { eventId: "fight/incoming/hit" },
  ]);
  expect(replayTimelineRecording(document, deadlineInput).events).toEqual([
    { eventId: "fight/incoming/hit", atMs: 2000 },
  ]);
  const inspected = timelineInspection.replay(deadlineSource, deadlineInput, 5000);
  expect(
    inspected.trace.slice(-2).map(({ phase, sourceEventIndex }) => [phase, sourceEventIndex]),
  ).toEqual([
    ["fight/outgoing", 40],
    [undefined, 41],
  ]);
});
