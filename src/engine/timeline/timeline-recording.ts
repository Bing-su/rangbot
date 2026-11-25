import { z } from "zod";

import type { timelineDocument } from "./timeline-document";
import { timelineRuntime } from "./timeline-runtime";

const time = z.number().int().nonnegative().max(10_000_000_000_000);
const recordingSchema = z
  .strictObject({
    version: z.literal(1),
    end_ms: time,
    observations: z.array(
      z.strictObject({
        at_ms: time,
        type: z.string().nonempty(),
        fields: z.record(z.string(), z.string()),
        source_event_index: z.number().int().nonnegative().optional(),
      }),
    ),
  })
  .superRefine((input, context) => {
    let previous = 0;
    for (const [index, observation] of input.observations.entries()) {
      if (observation.at_ms < previous || observation.at_ms > input.end_ms) {
        context.addIssue({
          code: "custom",
          path: ["observations", index, "at_ms"],
          message: "Observations must remain ordered within the recording",
        });
      }
      previous = observation.at_ms;
    }
  });

interface RecordingReplay {
  frame: ReturnType<typeof timelineRuntime.create>;
  events: { eventId: string; atMs: number }[];
  phases: { phaseId: string | undefined; atMs: number }[];
  diagnostics: { kind: string; id: string; sourceEventIndex: number | undefined }[];
}

interface TimelineRecordingInput {
  version: number;
  end_ms: number;
  observations: ReadonlyArray<z.input<typeof recordingSchema>["observations"][number]>;
}

type RecordedObservation = z.output<typeof recordingSchema>["observations"][number];
interface RecordingStep {
  observation?: RecordedObservation;
  input: {
    kind: "advance";
    atMs: number;
    sequence?: number;
    signals: { kind: string; fields: RecordedObservation["fields"] }[];
  };
  options?: Parameters<typeof timelineRuntime.step>[2];
}

function* recordingSteps(
  recording: z.output<typeof recordingSchema>,
  cutoffMs: number,
): Generator<RecordingStep> {
  if (!Number.isFinite(cutoffMs) || cutoffMs < 0 || cutoffMs > recording.end_ms) {
    throw new Error("Cutoff is outside recording");
  }
  for (const [index, observation] of recording.observations.entries()) {
    if (observation.at_ms > cutoffMs) {
      break;
    }
    // Preserve per-observation diagnostics while holding equal-time deadlines for the entire group.
    yield {
      observation,
      input: {
        kind: "advance",
        atMs: observation.at_ms,
        sequence: index,
        signals: [{ kind: observation.type, fields: observation.fields }],
      },
      options: {
        deferSettlement: recording.observations[index + 1]?.at_ms === observation.at_ms,
      },
    };
  }
  yield { input: { kind: "advance", atMs: cutoffMs, signals: [] } };
}

function replayTimelineRecording(
  document: ReturnType<typeof timelineDocument.read>,
  input: TimelineRecordingInput,
  cutoffMs = input.end_ms,
): RecordingReplay {
  const recording = recordingSchema.parse(input);
  let frame = timelineRuntime.create(document);
  const events: { eventId: string; atMs: number }[] = [];
  const phases: { phaseId: string | undefined; atMs: number }[] = [];
  const diagnostics: { kind: string; id: string; sourceEventIndex: number | undefined }[] = [];
  for (const step of recordingSteps(recording, cutoffMs)) {
    const previousPhase = frame.phaseId;
    frame = timelineRuntime.step(frame, step.input, step.options);
    if (frame.phaseId !== previousPhase) {
      phases.push({ phaseId: frame.phaseId, atMs: step.input.atMs });
    }
    events.push(...frame.cues.map((cue) => ({ eventId: cue.eventId, atMs: cue.eventDueMs })));
    diagnostics.push(
      ...frame.diagnostics.map((diagnostic) => ({
        ...diagnostic,
        sourceEventIndex: step.observation?.source_event_index,
      })),
    );
  }
  return { frame, events, phases, diagnostics };
}

export { recordingSchema, recordingSteps, replayTimelineRecording };
export type { TimelineRecordingInput };
