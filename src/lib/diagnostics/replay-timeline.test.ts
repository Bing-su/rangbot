import { router } from "$src/engine/encounter-router";
import type { replayRecordingSchema } from "$src/engine/replay-recording";
import { expect, it, vi } from "vite-plus/test";

import { collectReplayTimeline } from "./replay-timeline";

vi.setConfig({ testTimeout: 5000 });

it("projects sparse replay between inputs without advancing the recorded cursor", () => {
  const sourceId = "sparse";
  const inputs: ReturnType<typeof replayRecordingSchema.parse>["inputs"] = [
    { kind: "zoneSnapshot", zoneId: "86", elapsedMs: 0, sequence: 1, sourceId },
    {
      kind: "log",
      imported: false,
      elapsedMs: 0,
      sequence: 2,
      sourceId,
      line: "[12:00:00.000] ChatLog 00:0038::start",
    },
    { kind: "tick", elapsedMs: 6000, sequence: 3, sourceId },
  ];
  let state = router.create(
    [
      {
        id: "test",
        encounter: {
          zoneId: "86",
          timeline: `timeline 2 "Example" {
    start GameLog code="0038" line="start"
    event hit 1 name=Hit duration=2
  }`,
        },
      },
    ],
    sourceId,
  );
  const collector = collectReplayTimeline(inputs);
  for (const input of inputs) {
    state = router.step(state, input).state;
    collector.append(state, input.elapsedMs);
  }
  const cursor = collector.finish()?.createCursor();
  if (cursor === undefined) {
    throw new Error("Missing timeline");
  }
  const at = (atMs: number) => router.timeline(cursor.seek(atMs), { atMs }).display;
  expect(at(2000)).toMatchObject([{ active: true, remainingMs: 1000 }]);
  expect(at(4000)).toEqual([]);
  expect(at(500)).toMatchObject([{ active: false, remainingMs: 500 }]);
  expect(cursor.nextInputMs()).toBe(6000);
  expect(cursor.seek(6000)).toEqual(state);
});

it("seeks across checkpoints, preserving the order of inputs with the same time", () => {
  const sourceId = "seek-test";
  const inputs: ReturnType<typeof replayRecordingSchema.parse>["inputs"] = [
    { kind: "zoneSnapshot", zoneId: "86", elapsedMs: 0, sequence: 1, sourceId },
    {
      kind: "log",
      imported: false,
      elapsedMs: 0,
      sequence: 2,
      sourceId,
      line: "[12:00:00.000] ChatLog 00:0038::start",
    },
    ...Array.from({ length: 290 }, (_, index) => ({
      kind: "tick" as const,
      elapsedMs: 100 + Math.floor(index / 2) * 100,
      sequence: index + 3,
      sourceId,
    })),
  ];
  let state = router.create(
    [
      {
        id: "example",
        encounter: {
          zoneId: "86",
          timeline: `timeline 2 "Example" {
      start GameLog code="0038" line="start"
      event hit 18 name="Hit"
    }`,
        },
      },
    ],
    sourceId,
  );
  const recorded = collectReplayTimeline(inputs);
  for (const input of inputs) {
    state = router.step(state, input).state;
    recorded.append(state, input.elapsedMs);
  }
  const timeline = recorded.finish();
  expect(timeline).toMatchObject({ startMs: 0, firstTimelineMs: 0, endMs: 14500 });
  const cursor = timeline?.createCursor();
  expect(cursor?.seek(14500)).toBeDefined();
  expect(cursor?.seek(14500).session.sequence).toBe(292);
  expect(cursor?.seek(0).session.sequence).toBe(2);
  expect(cursor?.nextInputMs()).toBe(100);
  expect(cursor?.seek(6510).session.sequence).toBe(132);
  expect(cursor?.nextInputMs()).toBe(6600);
});
