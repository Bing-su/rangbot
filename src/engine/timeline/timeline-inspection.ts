import { timelineDocument } from "./timeline-document";
import type { CompiledTimeline } from "./timeline-document";
import { timelinePlan } from "./timeline-plan";
import { recordingSchema } from "./timeline-recording";
import { timelineRuntime } from "./timeline-runtime";

function inspect(input: string | CompiledTimeline) {
  const source = typeof input === "string" ? input : input.source;
  const document = timelineDocument.read(input);
  const owners = new Map(
    document.phases.flatMap((phase) =>
      timelinePlan
        .definitions({ ...document, events: [], phases: [phase] })
        .map((event) => [event, phase] as const),
    ),
  );
  const rows = timelinePlan.definitions(document).map((event) => {
    const phase = owners.get(event);
    return {
      key: JSON.stringify([phase?.id, event.id]),
      owner: phase?.id,
      id: event.id,
      name: event.name,
      authored: {
        line: source.slice(0, event.sourceSpan.start).split("\n").length,
        path: event.id.split("/").slice(0, -1).join(" / "),
        relativeMs: event.authoredAtMs,
      },
      atMs: event.atMs,
      durationMs: event.durationMs,
      syncs: event.syncs.map((sync) => ({
        kind: sync.kind,
        fields: sync.fields,
        startMs: (sync.atMs ?? event.atMs) - sync.beforeMs,
        endMs: (sync.atMs ?? event.atMs) + (sync.afterMs ?? 2500),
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

function replay(source: string | CompiledTimeline, input: unknown, cutoffMs: number) {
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

const timelineInspection = { inspect, replay };
export { timelineInspection };
