import type { Immutable } from "immer";
import { z } from "zod";

import { timelineState } from "./timeline-state";
import type { Frame, LoopExecution, UpcomingRow } from "./timeline-state";

const { clock, scope, dueTime } = timelineState;

// Project display rows without advancing execution or mutating its clocks.
const previewLoop = (
  frame: Immutable<Frame>,
  execution: Immutable<LoopExecution>,
  includes?: (eventId: string) => boolean,
): UpcomingRow[] => {
  if (execution.status !== "waiting" && execution.status !== "running") {
    return [];
  }
  const running = execution.status === "running" && execution.bodyId !== undefined,
    iteration = running ? execution.iteration + 1 : 0;
  if (execution.definition.count !== undefined && iteration >= execution.definition.count) {
    return [];
  }
  const parent = scope(frame, execution.scopeId),
    originMs = running
      ? clock(frame, execution.bodyId).originMs + execution.definition.everyMs
      : clock(frame, parent.clockId).originMs + parent.offsetMs + execution.definition.startMs,
    scopeId = JSON.stringify([execution.id, iteration]);
  // shortcut: Preview one pending iteration; expand by horizon if short cycles need more rows.
  return execution.definition.events.flatMap((event) => {
    const dueMs = originMs + event.atMs,
      remainingMs = dueMs - frame.atMs;
    if (
      !event.visible ||
      includes?.(event.id) === false ||
      remainingMs < 0 ||
      Math.abs(dueMs) > Number.MAX_SAFE_INTEGER
    ) {
      return [];
    }
    return [
      {
        active: false,
        durationMs: event.durationMs,
        eventId: event.id,
        occurrenceId: JSON.stringify([frame.generation, scopeId, event.id]),
        progress: 0,
        remainingMs,
        scopeId,
      },
    ];
  });
};

const upcoming = (
  frame: Immutable<Frame>,
  limit: number,
  includes?: (eventId: string) => boolean,
) => {
  const count = z.number().int().nonnegative().parse(limit),
    rows = frame.occurrences.flatMap((occurrence) => {
      const event = occurrence.definition,
        remainingMs = dueTime(frame, occurrence) - frame.atMs,
        active = remainingMs <= 0 && event.durationMs > 0,
        eligible = occurrence.points.some(
          (point) =>
            point.bindingId === undefined &&
            (point.status === "pending" || (point.status === "emitted" && remainingMs <= 0)),
        );
      if (
        !event.visible ||
        includes?.(event.id) === false ||
        !eligible ||
        (remainingMs < 0 && !active) ||
        (active && remainingMs + event.durationMs <= 0)
      ) {
        return [];
      }
      return [
        {
          active,
          durationMs: event.durationMs,
          eventId: event.id,
          occurrenceId: occurrence.id,
          progress: active ? -remainingMs / event.durationMs : 0,
          remainingMs: active ? remainingMs + event.durationMs : remainingMs,
          scopeId: occurrence.scopeId,
        },
      ];
    });
  if (count === 0) {
    return [];
  }
  rows.push(...frame.loops.flatMap((execution) => previewLoop(frame, execution, includes)));
  // Sort only the projection; rendering never changes branch, clock or cue state.
  // oxlint-disable-next-line unicorn/no-array-sort
  return rows.sort((left, right) => left.remainingMs - right.remainingMs).slice(0, count);
};

const timelineUpcoming = { upcoming };
export { timelineUpcoming };
