import { z } from "zod";

import { CompiledTimeline, timelineDocument } from "./timeline-document";
import { timelinePlan } from "./timeline-plan";
import { type TimelineRecordingInput, recordingSchema } from "./timeline-recording";
import { timelineRuntime } from "./timeline-runtime";
import { windowBounds } from "./timeline-time";

function inspect(input: string | CompiledTimeline) {
  const document = timelineDocument.read(input);
  const rows = timelinePlan.eventDefinitions(document).map(({ event, phase }) => {
    return {
      key: JSON.stringify([phase?.id, event.id]),
      owner: phase?.id,
      id: event.id,
      name: event.name,
      authored: {
        line: event.sourceLine,
        path: event.id.split("/").slice(0, -1).join(" / "),
        relativeMs: event.authoredAtMs,
      },
      atMs: event.atMs,
      durationMs: event.durationMs,
      syncs: event.syncs.map((sync) => ({
        kind: sync.kind,
        fields: sync.fields,
        ...windowBounds(sync, sync.atMs ?? event.atMs),
      })),
      exits: document.phases.flatMap((next) =>
        next.after
          .filter((after) => after.from === phase?.id)
          .map((after) => ({ target: next.id, atMs: after.atMs })),
      ),
    };
  });
  return { document, rows };
}

async function sourceSha256(input: string | CompiledTimeline): Promise<string> {
  const source = input instanceof CompiledTimeline ? input.source : input;
  const saved = z.object({ sha256: z.string() }).safeParse(source);
  if (saved.success) {
    return saved.data.sha256;
  }
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(z.string().parse(source)),
  );
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
}

function replay(
  source: string | CompiledTimeline,
  input: TimelineRecordingInput,
  cutoffMs: number,
) {
  const recording = recordingSchema.parse(input);
  if (!Number.isFinite(cutoffMs) || cutoffMs < 0 || cutoffMs > recording.end_ms) {
    throw new Error("Cutoff is outside recording");
  }
  let frame = timelineRuntime.create(timelineDocument.read(source), [], { trace: true });
  const trace = [];
  for (const [index, observation] of recording.observations.entries()) {
    if (observation.at_ms > cutoffMs) {
      break;
    }
    const previous = frame;
    frame = timelineRuntime.step(frame, {
      kind: "advance",
      atMs: observation.at_ms,
      sequence: index,
      signals: [{ kind: observation.type, fields: observation.fields }],
    });
    const corrected = frame.clocks.some((clock) =>
      previous.clocks.some((old) => old.id === clock.id && old.originMs !== clock.originMs),
    );
    trace.push({
      atMs: observation.at_ms,
      sourceEventIndex: observation.source_event_index,
      kind: observation.type,
      fields: observation.fields,
      phase: frame.phaseId,
      changedPhase: previous.phaseId !== frame.phaseId,
      corrected,
      cancelled: frame.cancelledScopes.filter(
        (scope) => !previous.cancelledScopes.some((old) => old.id === scope.id),
      ),
      diagnostics: frame.diagnostics,
      operations: frame.trace,
    });
  }
  frame = timelineRuntime.step(frame, { kind: "advance", atMs: cutoffMs, signals: [] });
  return { frame, trace, finalOperations: frame.trace };
}

const timelineInspection = { inspect, replay, sourceSha256 };
export { timelineInspection };
