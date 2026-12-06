import boundaryInput from "$project/tests/fixtures/timeline-contract/ability-deadline.json";
import boundaryTimeline from "$project/tests/fixtures/timeline-contract/ability-deadline.kdl?raw";
import parentSyncInput from "$project/tests/fixtures/timeline-contract/parent-sync-deadline.json";
import parentSyncTimeline from "$project/tests/fixtures/timeline-contract/parent-sync-deadline.kdl?raw";
import input from "$project/tests/fixtures/timeline-contract/phase-control.json";
import source from "$project/tests/fixtures/timeline-contract/phase-control.kdl?raw";
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
import { timelineInspection } from "./timeline-inspection";
import { recordingSchema, replayTimelineRecording } from "./timeline-recording";
import { timelineRuntime } from "./timeline-runtime";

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

it.each([
  { pattern: "A[1]", futureSync: false },
  { pattern: "A(1)", futureSync: false },
  { pattern: "A(1)", futureSync: true },
])(
  "settles a phase deadline independently of Ability filter eligibility ($pattern $futureSync)",
  ({ pattern, futureSync }) => {
    const authored = boundaryTimeline.replace('regex id "A(1)"', `regex id "${pattern}"`);
    const timeline = futureSync ? authored : authored.replace("sync 1 Ability id=A2", "");
    const caster = { id: "400000AB", name: "Boss" };
    const run = encounterDriver({ encounter: { zoneId: "326", timeline } }, "unrelated-ability");
    run.next(combatInput.zone(1, 0, "326"));
    run.log(0, combatInput.action("A1", caster));
    run.log(2000, combatInput.action("A2", caster));
    expect(run.session.structured?.frame.phaseId).toBe("one/next");

    const result = replayTimelineRecording(timelineDocument.read(timeline), boundaryInput);
    expect(result.frame.phaseId).toBe("one/next");
    expect(result.events).toEqual([{ eventId: "one/next/next-hit", atMs: 3000 }]);
    expect(result.diagnostics).toEqual([]);
    const inspection = timelineInspection.replay(timeline, boundaryInput, 3000);
    expect(inspection.frame.phaseId).toBe("one/next");
    expect(inspection.trace[1]?.fields.id).toBe("A2");
  },
);

it("preserves a case-sensitive Ability identifier in a portable recording", () => {
  const document = timelineDocument.read(`timeline 2 "Portable Ability" {
    start Ability { regex id "a[1]"; }
    event hit 1 name=Hit
  }`);
  const result = replayTimelineRecording(document, {
    version: 1,
    end_ms: 1000,
    observations: [{ at_ms: 0, type: "Ability", fields: { id: "a1" } }],
  });
  expect(result.events).toEqual([{ eventId: "hit", atMs: 1000 }]);
});

it("projects and enters a phase at the deadline corrected by its parent sync", () => {
  const caster = { id: "400000AB", name: "Boss" };
  const run = encounterDriver(
    { encounter: { zoneId: "326", timeline: parentSyncTimeline } },
    "parent-sync",
  );
  run.next(combatInput.zone(1, 0, "326"));
  for (const { at_ms: atMs, fields } of parentSyncInput.observations) {
    run.log(atMs, combatInput.action(fields.id, caster));
  }
  expect(run.session.structured?.frame.phaseId).toBe("one/opening");
  expect(run.tick(2199).structured?.frame.phaseId).toBe("one/opening");
  expect(run.tick(2200).structured?.frame.phaseId).toBe("one/next");

  const inspected = timelineInspection.replay(parentSyncTimeline, parentSyncInput, 2000);
  expect(inspected.frame.phaseId).toBe("one/opening");
  const forecast = timelineRuntime.project(inspected.frame, { horizonMs: 1000, maxRows: 10 });
  expect(forecast.rows.map(({ eventId, remainingMs }) => [eventId, remainingMs])).toEqual([
    ["one/next/next", 200],
  ]);
  expect(inspected.frame.phaseId).toBe("one/opening");

  const { phases, events, diagnostics } = replayTimelineRecording(
    timelineDocument.read(parentSyncTimeline),
    parentSyncInput,
  );
  expect({ phases, events, diagnostics }).toEqual({
    phases: [
      { phaseId: "one/opening", atMs: 0 },
      { phaseId: "one/next", atMs: 2200 },
    ],
    events: [{ eventId: "one/next/next", atMs: 2200 }],
    diagnostics: [],
  });
});
