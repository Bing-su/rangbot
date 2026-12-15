import { z } from "zod";

import { type RouteDefinition, router } from "./encounter-router";
import { inputAdapter } from "./input/input-adapter";
import { replayRecordingSchema } from "./replay-recording";
import { session } from "./session/session";
import type { SessionContextInput } from "./session/session-schema";

// oxlint-disable-next-line anti-slop/no-unknown-parameters -- Replay validates the authored encounter and the raw observation list.
const run = (encounter: unknown, input: unknown, context?: SessionContextInput) => {
    const events = z.array(z.unknown()).parse(input),
      frames: ReturnType<typeof session.create>[] = [];
    let current = session.create(encounter, context);
    for (const event of events) {
      current = session.step(current, event);
      frames.push(current);
    }
    return { current, frames };
  },
  // Preserve the existing replay arguments while allowing an explicit session context.
  runOrdered = (
    // oxlint-disable-next-line anti-slop/no-unknown-parameters -- Ordered replay validates the authored encounter through the live adapter.
    encounter: unknown,
    sourceId: string,
    input: readonly unknown[],
    context?: SessionContextInput,
  ) => {
    const events = z.array(z.unknown()).parse(input),
      frames: ReturnType<typeof inputAdapter.step>[] = [];
    let current = inputAdapter.create(encounter, sourceId, context);
    for (const event of events) {
      const frame = inputAdapter.step(current, event);
      current = frame.state;
      frames.push(frame);
    }
    return { current, frames };
  },
  runRouted = (
    encounters: readonly RouteDefinition[],
    sourceId: string,
    input: readonly unknown[],
    context?: SessionContextInput,
  ) => {
    const events = z.array(z.unknown()).parse(input),
      frames: ReturnType<typeof router.step>[] = [];
    let current = router.create(encounters, sourceId, context);
    for (const event of events) {
      const frame = router.step(current, event);
      current = frame.state;
      frames.push(frame);
    }
    return { current, frames };
  },
  // Inspection and seeking must apply the same observation before stepping an input.
  recordedInputs = (
    recording: Pick<z.output<typeof replayRecordingSchema>, "inputs" | "logLanguageChanges">,
  ) => {
    const languages = new Map(
      recording.logLanguageChanges?.map(({ inputIndex, logLanguage }) => [inputIndex, logLanguage]),
    );
    return {
      length: recording.inputs.length,
      step(state: ReturnType<typeof router.create>, index: number) {
        const logLanguage = languages.get(index);
        const current =
          logLanguage === undefined
            ? state
            : router.setContext(state, { ...state.sourceSession.context, logLanguage });
        return router.step(current, recording.inputs[index]);
      },
    };
  },
  recordingFrames = function* (
    encounters: readonly RouteDefinition[],
    recording: z.output<typeof replayRecordingSchema>,
  ) {
    const available = new Map(encounters.map((entry) => [entry.id, entry]));
    if (available.size !== encounters.length) {
      throw new Error("Available encounter IDs must be unique");
    }
    const ordered = recording.encounterIds.map((id) => {
      const entry = available.get(id);
      if (entry === undefined) {
        throw new Error(`Recording encounter is unavailable: ${id}`);
      }
      return { id, encounter: entry.encounter, zoneIds: entry.zoneIds };
    });
    let current = router.create(ordered, recording.sourceId, recording.context);
    const inputs = recordedInputs(recording);
    for (const [index, event] of recording.inputs.entries()) {
      const frame = inputs.step(current, index);
      current = frame.state;
      yield { input: event, frame };
    }
    return current;
  },
  // oxlint-disable-next-line anti-slop/no-unknown-parameters -- Imported recordings are validated here before routing any observation.
  runRecording = (encounters: readonly RouteDefinition[], input: unknown) => {
    const playback = recordingFrames(encounters, replayRecordingSchema.parse(input));
    const frames: ReturnType<typeof router.step>[] = [];
    let next = playback.next();
    while (next.done !== true) {
      frames.push(next.value.frame);
      next = playback.next();
    }
    return { current: next.value, frames };
  },
  replay = { run, runOrdered, runRouted, runRecording, recordingFrames, recordedInputs };

export { replay };
