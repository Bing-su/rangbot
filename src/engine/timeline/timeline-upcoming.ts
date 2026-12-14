import type { Immutable } from "immer";
import { z } from "zod";

import { timelineState } from "./timeline-state";
import type { Event, Frame, Loop, UpcomingRow } from "./timeline-state";
import { windowBounds } from "./timeline-time";

const { clock, scope, dueTime, scheduledPhase } = timelineState;
const optionsSchema = z.strictObject({
  horizonMs: z.number().finite().nonnegative().max(Number.MAX_SAFE_INTEGER),
  maxRows: z.number().int().nonnegative().max(Number.MAX_SAFE_INTEGER),
});
interface Projection {
  frame: Immutable<Frame>;
  rows: ProjectionRow[];
  budget: number;
  limited: boolean;
  horizon: number;
  alternatives: Alternative[];
}
type ProjectionRow = UpcomingRow & { sourceOffset: number };
interface Alternative {
  scopeId: string;
  joinScopeId: string | undefined;
  current: boolean;
  choiceId: string;
  choiceAtMs: number;
  optionId: string;
  atMs: number;
  state: "waiting" | "open" | "unresolved";
  rows: ProjectionRow[];
  omitted: number;
}
function compareRows(left: ProjectionRow, right: ProjectionRow) {
  return left.remainingMs - right.remainingMs || left.sourceOffset - right.sourceOffset;
}

function upcomingRow({ sourceOffset: _sourceOffset, ...row }: ProjectionRow): UpcomingRow {
  return row;
}

function eventRoute(event: Immutable<Event>, relative = false): UpcomingRow["route"] {
  if (relative) {
    return "unresolved";
  }
  if (event.shared) {
    return "common";
  }
  return event.selected ? "selected" : "common";
}
function spend(result: Projection) {
  if (result.budget === 0) {
    result.limited = true;
    return false;
  }
  result.budget -= 1;
  return true;
}
function append(
  result: Projection,
  event: Immutable<Event>,
  originMs: number,
  endMs: number,
  scopeId: string,
  options: {
    includeBoundary?: boolean;
    previewPhaseScopeId?: string | undefined;
    loop?: UpcomingRow["loop"];
  } = {},
) {
  if (!spend(result)) {
    return;
  }
  const dueMs = originMs + event.atMs;
  if (
    !event.visible ||
    dueMs < result.frame.atMs ||
    dueMs > result.horizon ||
    dueMs > endMs ||
    (dueMs === endMs && options.includeBoundary !== true)
  ) {
    return;
  }
  const row: ProjectionRow = {
    sourceOffset: event.sourceOffset,
    active: false,
    durationMs: event.durationMs,
    eventId: event.id,
    occurrenceId: JSON.stringify([result.frame.generation, scopeId, event.id]),
    progress: 0,
    remainingMs: dueMs - result.frame.atMs,
    scopeId,
    originBasis: "scheduled",
    route: eventRoute(event),
  };
  if (options.previewPhaseScopeId !== undefined) {
    row.previewPhaseScopeId = options.previewPhaseScopeId;
  }
  if (options.loop !== undefined) {
    row.loop = options.loop;
  }
  result.rows.push(row);
}
function optionRows(
  result: Projection,
  option: Immutable<Frame["document"]["phases"][number]>,
  atMs: number,
  deadline: number,
) {
  const rows: ProjectionRow[] = [],
    candidate = { ...result, rows };
  const next = scheduledPhase(result.frame.document, option.id);
  const endMs = next === undefined ? deadline : atMs + next.afterMs;
  for (const event of option.events) {
    if (!event.shared) {
      append(candidate, event, atMs, endMs, JSON.stringify([option.id, atMs]), {
        includeBoundary: next !== undefined,
      });
    }
  }
  result.budget = candidate.budget;
  result.limited ||= candidate.limited;
  for (const row of rows) {
    row.route = "unresolved";
  }
  rows.sort(compareRows);
  return rows;
}
function previewScopeId(phaseId: string, originMs: number) {
  return JSON.stringify(["preview", phaseId, originMs]);
}

function choiceSuccessor(
  frame: Projection["frame"],
  stepId: string,
  choiceId: string,
  deadline: number,
) {
  // Repeated choices must match this execution even if the final candidate lands after the join.
  const successor = scheduledPhase(frame.document, stepId);
  return successor?.joinedChoiceId === choiceId
    ? previewScopeId(successor.phase.id, deadline)
    : undefined;
}

function selectionState(
  windows: readonly { startMs: number; endMs: number }[],
  closedThroughMs: number,
  atMs: number,
): Alternative["state"] {
  const remaining = windows.filter((window) => window.endMs > closedThroughMs);
  if (remaining.length === 0) {
    return "unresolved";
  }
  return remaining.some((window) => window.startMs <= atMs) ? "open" : "waiting";
}
function choiceRows(
  result: Projection,
  stepId: string,
  originMs: number,
  deadline: number,
  activeClock?: Immutable<Frame["clocks"][number]>,
) {
  const choice = result.frame.document.choices.find((item) => item.stepId === stepId);
  if (choice === undefined) {
    return;
  }
  const joinScopeId = choiceSuccessor(result.frame, stepId, choice.id, deadline);
  const closedThroughMs = Math.max(
    result.frame.atMs,
    originMs + (activeClock?.elapsedBeforeCorrectionMs ?? 0),
  );
  for (const { id: optionId } of choice.options) {
    if (!spend(result)) {
      return;
    }
    const option = result.frame.document.phases.find((phase) => phase.id === optionId);
    const expectedAtMs = option?.enter[0]?.atMs;
    if (option === undefined || expectedAtMs === undefined) {
      throw new Error(`Missing choice option time: ${optionId}`);
    }
    const atMs = originMs + expectedAtMs;
    const windows = option.enter.map((signal) => windowBounds(signal, atMs));
    if (atMs > result.horizon || !windows.some(({ startMs }) => startMs < deadline)) {
      continue;
    }
    result.alternatives.push({
      scopeId: previewScopeId(stepId, originMs),
      joinScopeId,
      current: activeClock !== undefined,
      choiceId: choice.id,
      choiceAtMs: originMs + choice.atMs,
      optionId,
      atMs,
      omitted: 0,
      state: selectionState(windows, closedThroughMs, result.frame.atMs),
      rows: optionRows(result, option, atMs, deadline),
    });
  }
}
function loopRows(
  result: Projection,
  definition: Immutable<Loop>,
  originMs: number,
  loop: NonNullable<UpcomingRow["loop"]>,
  endMs: number,
  previewPhaseScopeId?: string,
) {
  let current = loop.scheduled ? 0 : loop.iteration + 1,
    origin = originMs;
  while (
    origin <= result.horizon &&
    origin < endMs &&
    (definition.count === undefined || current < definition.count)
  ) {
    if (!spend(result)) {
      return;
    }
    const scopeId = JSON.stringify([loop.id, current]);
    for (const event of definition.events) {
      append(result, event, origin, endMs, scopeId, { previewPhaseScopeId, loop });
    }
    current += 1;
    origin += definition.everyMs;
  }
}
function currentRows(result: Projection, deadline: number, closingStepScopeId: string | undefined) {
  const { frame } = result;
  for (const occurrence of frame.occurrences) {
    if (!spend(result)) {
      return;
    }
    const event = occurrence.definition,
      owner = scope(frame, occurrence.scopeId);
    const dueMs = dueTime(frame, occurrence),
      remainingMs = dueMs - frame.atMs;
    const active = remainingMs <= 0 && event.durationMs > 0;
    const eligible = occurrence.points.some(
      (point) =>
        point.bindingId === undefined &&
        // Delivery stays consumed, but a corrected future row is useful again.
        (point.status === "pending" || point.status === "emitted"),
    );
    if (
      !event.visible ||
      !eligible ||
      dueMs > result.horizon ||
      (owner.parentId !== undefined &&
        (dueMs > deadline || (dueMs === deadline && owner.id !== closingStepScopeId))) ||
      (remainingMs < 0 && !active) ||
      (active && remainingMs + event.durationMs <= 0)
    ) {
      continue;
    }
    result.rows.push({
      sourceOffset: event.sourceOffset,
      active,
      durationMs: event.durationMs,
      eventId: event.id,
      occurrenceId: occurrence.id,
      progress: active ? -remainingMs / event.durationMs : 0,
      remainingMs: active ? remainingMs + event.durationMs : remainingMs,
      scopeId: owner.id,
      originBasis: clock(frame, owner.clockId).originBasis,
      route: eventRoute(event),
    });
  }
}
function loopMarker(
  execution: Projection["frame"]["loops"][number],
): NonNullable<UpcomingRow["loop"]> {
  return {
    id: execution.id,
    iteration: execution.iteration,
    total: execution.definition.count,
    scheduled: execution.status !== "running" || execution.bodyId === undefined,
  };
}
function activeLoops(result: Projection, deadline: number) {
  const { frame } = result;
  for (const execution of frame.loops) {
    if (!spend(result)) {
      return;
    }
    if (execution.status !== "waiting" && execution.status !== "running") {
      continue;
    }
    const parent = scope(frame, execution.scopeId);
    const marker = loopMarker(execution);
    const first =
      !marker.scheduled && execution.bodyId !== undefined
        ? clock(frame, execution.bodyId).originMs + execution.definition.everyMs
        : clock(frame, parent.clockId).originMs + parent.offsetMs + execution.definition.startMs;
    loopRows(result, execution.definition, first, marker, deadline);
  }
}
function scheduledRows(
  result: Projection,
  first: ReturnType<typeof scheduledPhase>,
  startMs: number,
) {
  let next = first,
    origin = startMs;
  while (next !== undefined && origin <= result.horizon && spend(result)) {
    const phase = next.phase;
    next = scheduledPhase(result.frame.document, phase.id);
    const endMs = next === undefined ? Number.POSITIVE_INFINITY : origin + next.afterMs;
    const scopeId = previewScopeId(phase.id, origin);
    choiceRows(result, phase.id, origin, endMs);
    for (const event of phase.events) {
      append(result, event, origin, endMs, scopeId, { includeBoundary: true });
    }
    for (const loop of phase.loops) {
      loopRows(
        result,
        loop,
        origin + loop.startMs,
        {
          id: `${scopeId}/${loop.id}`,
          iteration: 0,
          total: loop.count,
          scheduled: true,
        },
        endMs,
        scopeId,
      );
    }
    origin = endMs;
  }
}
function finish(result: Projection, maxRows: number) {
  let reason: "budget" | "maxRows" | undefined,
    remaining = maxRows;
  if (result.limited) {
    reason = "budget";
  } else if (result.rows.length > maxRows) {
    reason = "maxRows";
  }
  // Only the new projection is sorted; execution state stays immutable.
  result.rows.sort(compareRows);
  const alternatives = result.alternatives.map(
    (alternative): Omit<Alternative, "rows"> & { rows: UpcomingRow[] } => ({
      ...alternative,
      rows: [],
    }),
  );
  let pending = result.alternatives.map((alternative, option) => ({ alternative, option }));
  for (let index = 0; remaining > 0 && pending.length > 0; index += 1) {
    pending = pending.filter(({ alternative }) => index < alternative.rows.length);
    for (const { option, alternative } of pending) {
      const row = alternative.rows[index];
      const target = alternatives[option];
      if (row !== undefined && target !== undefined && remaining > 0) {
        target.rows.push(upcomingRow(row));
        remaining -= 1;
      }
    }
  }
  for (const [index, alternative] of alternatives.entries()) {
    alternative.omitted = (result.alternatives[index]?.rows.length ?? 0) - alternative.rows.length;
    if (alternative.omitted > 0) {
      reason ??= "maxRows";
    }
  }
  return {
    rows: result.rows.slice(0, maxRows).map(upcomingRow),
    alternatives,
    truncated: reason !== undefined,
    reason,
  };
}
function project(frame: Immutable<Frame>, input: z.input<typeof optionsSchema>) {
  const { horizonMs, maxRows } = optionsSchema.parse(input);
  const result: Projection = {
    frame,
    rows: [],
    budget: 10_000,
    limited: false,
    horizon: frame.atMs + horizonMs,
    alternatives: [],
  };
  if (result.horizon > Number.MAX_SAFE_INTEGER) {
    throw new RangeError("Projection horizon exceeds the safe time range");
  }
  if (frame.timelineError !== undefined) {
    return finish(result, maxRows);
  }
  const root = frame.scopes.find((owner) => owner.parentId === undefined);
  const activeOwner =
    root === undefined ? undefined : frame.scopes.find((owner) => owner.parentId === root.id);
  const next = scheduledPhase(frame.document, frame.phaseId);
  const deadline =
    next === undefined || activeOwner === undefined
      ? Number.POSITIVE_INFINITY
      : clock(frame, activeOwner.clockId).originMs + next.afterMs;
  // The outgoing step can preview its last attack even when the transition takes precedence.
  currentRows(result, deadline, activeOwner?.id);
  if (activeOwner !== undefined && frame.phaseId !== undefined) {
    const current = clock(frame, activeOwner.clockId);
    choiceRows(result, frame.phaseId, current.originMs, deadline, current);
  }
  activeLoops(result, deadline);
  scheduledRows(result, next, deadline);
  return finish(result, maxRows);
}
const upcoming = (frame: Immutable<Frame>, maxRows: number) =>
  project(frame, { horizonMs: 3_600_000, maxRows }).rows;
const forDisplay = (frame: Immutable<Frame>) =>
  project(frame, { horizonMs: 3_600_000, maxRows: 10_000 });
const timelineUpcoming = { forDisplay, project, upcoming, loopMarker };
export { eventRoute, timelineUpcoming };
