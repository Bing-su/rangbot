import input from "$project/tests/fixtures/timeline-contract/phase-control.json";
import source from "$project/tests/fixtures/timeline-contract/phase-control.kdl?raw";
import { expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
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
