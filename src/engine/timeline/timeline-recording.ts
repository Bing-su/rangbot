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

function replayTimelineRecording(
  document: ReturnType<typeof timelineDocument.read>,
  input: TimelineRecordingInput,
): RecordingReplay {
  const recording = recordingSchema.parse(input);
  let frame = timelineRuntime.create(document);
  const events: { eventId: string; atMs: number }[] = [];
  const phases: { phaseId: string | undefined; atMs: number }[] = [];
  const diagnostics: { kind: string; id: string; sourceEventIndex: number | undefined }[] = [];
  const steps = [
    ...recording.observations.map((observation) => ({
      atMs: observation.at_ms,
      signals: [{ kind: observation.type, fields: observation.fields }],
      sourceEventIndex: observation.source_event_index,
    })),
    { atMs: recording.end_ms, signals: [], sourceEventIndex: undefined },
  ];
  for (const step of steps) {
    const previousPhase = frame.phaseId;
    frame = timelineRuntime.step(frame, {
      kind: "advance",
      atMs: step.atMs,
      signals: step.signals,
    });
    if (frame.phaseId !== previousPhase) {
      phases.push({ phaseId: frame.phaseId, atMs: step.atMs });
    }
    events.push(...frame.cues.map((cue) => ({ eventId: cue.eventId, atMs: cue.eventDueMs })));
    diagnostics.push(
      ...frame.diagnostics.map((diagnostic) => ({
        ...diagnostic,
        sourceEventIndex: step.sourceEventIndex,
      })),
    );
  }
  return { frame, events, phases, diagnostics };
}

export { recordingSchema, replayTimelineRecording };
export type { TimelineRecordingInput };
