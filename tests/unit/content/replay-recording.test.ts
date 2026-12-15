import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { registry } from "$src/content/registry";
import { router } from "$src/engine/encounter-router";
import { replay } from "$src/engine/replay";
import { createReplayRecorder, replayRecordingSchema } from "$src/engine/replay-recording";
import { expect, it, vi } from "vite-plus/test";
import { z } from "zod";

vi.setConfig({ testTimeout: 5000 });
const metadata = {
  formatVersion: 1 as const,
  revision: "synthetic-test-revision",
  encounterIds: ["dt-raid-r1n", "dt-raid-r3s"],
  sourceId: "recorded-source",
  context: { logLanguage: "en", options: { barbarousBarrageKnockback: "all" } },
  contentLanguage: "ko",
};
const encounters = metadata.encounterIds.map((id) => {
  const entry = registry.find((candidate) => candidate.id === id);
  if (entry === undefined) {
    throw new Error(`Missing ${id}`);
  }
  return { id: entry.id, encounter: entry.encounter, zoneIds: entry.zoneIds };
});
const opening = [
  { kind: "zoneSnapshot", sequence: 1, elapsedMs: 0, zoneId: "4CE" },
  {
    kind: "playerSnapshot",
    sequence: 2,
    elapsedMs: 0,
    playerId: "10000001",
    playerName: "Player",
    job: 24,
  },
  {
    kind: "log",
    sequence: 3,
    elapsedMs: 100,
    imported: false,
    line: "[12:00:00.000] Tether 23:40000002:Brute Distortion:10000001:Player:0000:0000:0112:0000:0000:0000",
  },
];
const response = (sequence: number, elapsedMs: number, sampledAtMs: number) => ({
  kind: "positionQueryResult",
  sequence,
  elapsedMs,
  requestId: "3:1",
  result: { kind: "positions", positions: [{ actorId: "40000002", sampledAtMs, x: 100, y: 80 }] },
});

function recordScenario() {
  const inputs: Record<string, InputFixture>[] = opening.map((input) =>
    Object.assign({}, input, { sourceId: metadata.sourceId }),
  );
  let live = router.create(encounters, metadata.sourceId, metadata.context);
  const frames = inputs.map((input) => {
    const frame = router.step(live, input);
    live = frame.state;
    return frame;
  });
  const request = live.session.positionRequests[0];
  if (request === undefined) {
    throw new Error("Expected a routed position request");
  }
  for (const reply of [response(4, 1050, 0), response(5, 1080, 1080)]) {
    const input = { ...reply, sourceId: metadata.sourceId, requestId: request.requestId };
    inputs.push(input);
    const frame = router.step(live, input);
    live = frame.state;
    frames.push(frame);
  }
  return { inputs, frames };
}

it("round-trips stale and fresh replies with the same registration order as the live router", () => {
  const { inputs, frames } = recordScenario();
  const original = { ...metadata, inputs };
  const recorder = createReplayRecorder(metadata);
  for (const input of inputs) {
    expect(recorder.append(input)).toBe("recording");
  }
  recorder.stop();
  const recording = replayRecordingSchema.parse(JSON.parse(JSON.stringify(recorder.snapshot())));
  const replayed = replay.runRouted(
    encounters,
    recording.sourceId,
    recording.inputs,
    recording.context,
  );
  expect(recording).toEqual(original);
  expect(frames[2]?.state.session.positionRequests[0]?.requestId).not.toBe("3:1");
  expect(replayed.frames).toStrictEqual(frames);
  expect(replayed.frames[3]?.state.session.alerts).toEqual([]);
  expect(replayed.current.session.alerts).toMatchObject([
    { contentId: "dt-raid-r3s", messageKey: "tethered", dueMs: 1080, values: { dir: "N" } },
  ]);
  const [firstEncounter, secondEncounter] = encounters;
  if (firstEncounter === undefined || secondEncounter === undefined) {
    throw new Error("The replay fixture requires two encounters");
  }
  expect(
    replay.runRouted(
      [secondEncounter, firstEncounter],
      recording.sourceId,
      recording.inputs,
      recording.context,
    ).current.session.alerts,
  ).toEqual([]);
});

it("stops at the exact UTF-8 export limit without evicting the recorded prefix", () => {
  const first = {
    sourceId: metadata.sourceId,
    sequence: 1,
    elapsedMs: 0,
    kind: "log",
    imported: false,
    line: "한글 😀",
  };
  const prefix = { ...metadata, inputs: [first] };
  const limit = new TextEncoder().encode(JSON.stringify(prefix)).byteLength;
  const recorder = createReplayRecorder(metadata, limit);
  expect(recorder.append(first)).toBe("recording");
  expect(recorder.bytes).toBe(limit);
  expect(recorder.append({ ...first, sequence: 2 })).toBe("limit");
  expect(
    recorder.append({ sourceId: metadata.sourceId, sequence: 3, elapsedMs: 1, kind: "tick" }),
  ).toBe("limit");
  recorder.stop();
  expect(recorder.status).toBe("limit");
  expect(recorder.snapshot()).toEqual(prefix);
});

it("owns its inputs and exports independent snapshots", () => {
  const header = structuredClone(metadata);
  const recorder = createReplayRecorder(header);
  const input = {
    sourceId: metadata.sourceId,
    kind: "zoneSnapshot",
    sequence: 1,
    elapsedMs: 0,
    zoneId: "4CE",
  };
  recorder.append(input);
  header.context.options.barbarousBarrageKnockback = "none";
  input.elapsedMs = 900;
  const first = recorder.snapshot();
  first.context.options["barbarousBarrageKnockback"] = "first";
  expect(recorder.snapshot()).toMatchObject({
    context: { options: { barbarousBarrageKnockback: "all" } },
    inputs: [{ elapsedMs: 0 }],
  });
  recorder.stop();
  expect(recorder.append({ ...input, sequence: 2 })).toBe("stopped");
  expect(recorder.snapshot().inputs).toHaveLength(1);
});

it.each([
  { sourceId: "other", sequence: 2, elapsedMs: 11, kind: "tick" },
  { sourceId: metadata.sourceId, sequence: 1, elapsedMs: 11, kind: "tick" },
  { sourceId: metadata.sourceId, sequence: 2, elapsedMs: 9, kind: "tick" },
  { sourceId: metadata.sourceId, sequence: 2, elapsedMs: -1, kind: "tick" },
  { sourceId: metadata.sourceId, sequence: 2, elapsedMs: 11, kind: "unknown" },
])("stops before an invalid input can leave a hidden hole: %j", (input) => {
  const recorder = createReplayRecorder(metadata);
  recorder.append({ ...opening[0], sourceId: metadata.sourceId, elapsedMs: 10 });
  expect(recorder.append(input)).toBe("invalidInput");
  expect(
    recorder.append({ sourceId: metadata.sourceId, sequence: 3, elapsedMs: 12, kind: "tick" }),
  ).toBe("invalidInput");
  expect(recorder.snapshot().inputs).toHaveLength(1);
});

it("rejects an invalid limit or metadata that cannot fit before collection begins", () => {
  expect(() => createReplayRecorder(metadata, 0)).toThrow("Too small");
  expect(() => createReplayRecorder(metadata, 1)).toThrow(
    "Replay metadata exceeds the recording limit",
  );
});

it("retains exact overlay JSON tokens and unavailable replies without inventing evidence", () => {
  const payload = '{"type":"CombatantMemory","id":9007199254740993}';
  const original = {
    ...metadata,
    inputs: [
      {
        sourceId: metadata.sourceId,
        sequence: 1,
        elapsedMs: 0,
        kind: "overlayEvent",
        imported: false,
        payload,
      },
      {
        sourceId: metadata.sourceId,
        sequence: 2,
        elapsedMs: 1,
        kind: "positionQueryResult",
        requestId: "1:0",
        result: { kind: "unavailable" },
      },
    ],
  };
  expect(replayRecordingSchema.parse(JSON.parse(JSON.stringify(original)))).toEqual(original);
});

it.each([
  { formatVersion: 2 },
  { revision: "" },
  { context: { options: {} } },
  {
    inputs: [
      {
        kind: "positionQueryResult",
        requestId: "3:1",
        result: { kind: "positions", positions: [{ x: "unknown" }] },
      },
    ],
  },
])("rejects an unsupported or incomplete recording envelope: %j", (invalid) => {
  expect(() => replay.runRecording(encounters, { ...metadata, inputs: [], ...invalid })).toThrow(
    z.ZodError,
  );
});

it.each([
  { sourceId: "wrong-source", sequence: 2, elapsedMs: 1, error: "Unexpected input source" },
  {
    sourceId: metadata.sourceId,
    sequence: 1,
    elapsedMs: 1,
    error: "Input sequence is out of order",
  },
])("keeps ordered-adapter rejection for $error after import", ({ error, ...input }) => {
  const recording = replayRecordingSchema.parse({
    ...metadata,
    inputs: [
      { ...opening[0], sourceId: metadata.sourceId },
      { ...input, kind: "tick" },
    ],
  });
  expect(() => replay.runRecording(encounters, recording)).toThrow(error);
});

it("loads a recording in its original registration order from the available registry", () => {
  const { inputs, frames } = recordScenario();
  const available = [...registry];
  available.reverse();
  const replayed = replay.runRecording(available, { ...metadata, inputs });
  expect(replayed.frames).toStrictEqual(frames);
  expect(replayed.current.session.alerts).toMatchObject([
    { contentId: "dt-raid-r3s", messageKey: "tethered", dueMs: 1080, values: { dir: "N" } },
  ]);
});

it("reports an unavailable recorded encounter instead of silently replaying a subset", () => {
  expect(() => replay.runRecording([], { ...metadata, inputs: [] })).toThrow(
    "Recording encounter is unavailable: dt-raid-r1n",
  );
});

it("replays another revision without changing recorded evidence", () => {
  const { inputs } = recordScenario();
  const recording = { ...metadata, inputs };
  const serialized = JSON.stringify(recording);
  const original = replay.runRecording(encounters, recording);
  const compared = replay.runRecording(encounters, { ...recording, revision: "another-build" });
  expect(compared).toStrictEqual(original);
  expect(JSON.stringify(recording)).toBe(serialized);
  expect(() => replay.runRecording([], recording)).toThrow("Recording encounter is unavailable");
});

it("rejects ambiguous available registrations and duplicate recorded registrations", () => {
  expect(() =>
    replay.runRecording([...encounters, ...encounters], {
      ...metadata,
      inputs: [],
    }),
  ).toThrow("Available encounter IDs must be unique");
  expect(() =>
    replay.runRecording(encounters, {
      ...metadata,
      encounterIds: ["dt-raid-r1n", "dt-raid-r1n"],
      inputs: [],
    }),
  ).toThrow("Encounter IDs must be unique");
});

it("streams the same query-dependent frames without retaining a history in the iterator", () => {
  const { inputs, frames } = recordScenario();
  const recording = replayRecordingSchema.parse({ ...metadata, inputs });
  const playback = replay.recordingFrames(encounters, recording);
  for (const [index, frame] of frames.entries()) {
    expect(playback.next()).toStrictEqual({
      done: false,
      value: { input: recording.inputs[index], frame },
    });
  }
  expect(playback.next()).toStrictEqual({ done: true, value: frames.at(-1)?.state });
});

it("does not process a later input until the consumer requests its frame", () => {
  const playback = replay.recordingFrames(
    encounters,
    replayRecordingSchema.parse({
      ...metadata,
      inputs: [
        { ...opening[0], sourceId: metadata.sourceId },
        { kind: "tick", sourceId: "wrong-source", sequence: 2, elapsedMs: 1 },
      ],
    }),
  );
  expect(playback.next().done).toBe(false);
  expect(() => playback.next()).toThrow("Unexpected input source");
});

it("returns the initial router state for an empty recording", () => {
  const recording = { ...metadata, inputs: [] };
  const initial = router.create(encounters, metadata.sourceId, metadata.context);
  expect(
    replay.recordingFrames(encounters, replayRecordingSchema.parse(recording)).next(),
  ).toStrictEqual({
    done: true,
    value: initial,
  });
  expect(replay.runRecording(encounters, recording)).toStrictEqual({
    current: initial,
    frames: [],
  });
});

it("allows the consumer to stop before a later invalid input is executed", () => {
  const playback = replay.recordingFrames(
    encounters,
    replayRecordingSchema.parse({
      ...metadata,
      inputs: [
        { ...opening[0], sourceId: metadata.sourceId },
        { kind: "tick", sourceId: "wrong-source", sequence: 2, elapsedMs: 1 },
      ],
    }),
  );
  for (const { frame } of playback) {
    expect(frame.state.session.sequence).toBe(1);
    break;
  }
  expect(playback.next()).toEqual({ done: true, value: undefined });
});

it("accounts for detection before the first input without leaving a dangling change at the byte limit", () => {
  const input = { kind: "tick", sequence: 1, elapsedMs: 0, sourceId: metadata.sourceId };
  const recorder = createReplayRecorder(metadata);
  recorder.append(input, "ko");
  const saved = recorder.snapshot();
  expect(replay.runRecording(encounters, saved).current.session.context.logLanguage).toBe("ko");
  const bytes = new TextEncoder().encode(JSON.stringify(saved)).length;
  const limited = createReplayRecorder(metadata, bytes - 1);
  expect(limited.append(input, "ko")).toBe("limit");
  expect(limited.snapshot()).toEqual({ ...metadata, inputs: [] });
  for (const indices of [[1], [0, 0], [-1]]) {
    const logLanguageChanges = indices.map((inputIndex) => ({ inputIndex, logLanguage: "ja" }));
    expect(replayRecordingSchema.safeParse({ ...saved, logLanguageChanges }).success).toBe(false);
  }
});
