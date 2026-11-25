import input from "$project/tests/fixtures/timeline-contract/phase-control.json";
import source from "$project/tests/fixtures/timeline-contract/phase-control.kdl?raw";
import { expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
import { recordingSchema, replayTimelineRecording } from "./timeline-recording";

vi.setConfig({ testTimeout: 5000 });

it("replays portable observations without inventing a start or an ACT actor ID", () => {
  const result = replayTimelineRecording(timelineDocument.read(source), input);
  expect(result.events.map((event) => event.eventId)).toEqual([
    "first/main/first-hit",
    "second/main/second-zero",
    "root",
    "second/main/second-hit",
  ]);
  expect(result.frame.running).toBe(false);
  expect(result.diagnostics).toEqual([]);
});

it.each([
  {
    observations: [
      { at_ms: 2, type: "Pull", fields: {} },
      { at_ms: 1, type: "Pull", fields: {} },
    ],
  },
  { observations: [{ at_ms: 11, type: "Pull", fields: {} }] },
])("rejects reordered or out-of-range observations %j", ({ observations }) => {
  expect(() => recordingSchema.parse({ version: 1, end_ms: 10, observations })).toThrow(
    "Observations must remain ordered",
  );
});

it("preserves provenance as metadata", () => {
  const parsed = recordingSchema.parse({
    version: 1,
    end_ms: 0,
    observations: [{ at_ms: 0, type: "Pull", fields: {}, source_event_index: 42 }],
  });
  expect(parsed.observations[0]?.source_event_index).toBe(42);
  expect(parsed.observations[0]?.fields).toEqual({});
});

it("attributes a sync diagnostic to its own observation within a timestamp", () => {
  const document = timelineDocument.read(`timeline 2 "Sync provenance" {
    start Pull
    sync 3 Advance
    event crossed 2 name=Crossed
  }`);
  const result = replayTimelineRecording(document, {
    version: 1,
    end_ms: 1500,
    observations: [
      { at_ms: 0, type: "Pull", fields: {} },
      { at_ms: 1500, type: "Advance", fields: {}, source_event_index: 42 },
      { at_ms: 1500, type: "Checkpoint", fields: {}, source_event_index: 43 },
    ],
  });
  expect(result.diagnostics).toMatchObject([{ kind: "skipped", sourceEventIndex: 42 }]);
  expect(result.events).toEqual([]);
});
