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
  rows: UpcomingRow[];
  budget: number;
  limited: boolean;
  horizon: number;
  includes: ((id: string) => boolean) | undefined;
  alternatives: Alternative[];
}
interface Alternative {
  choiceId: string;
  choiceAtMs: number;
  optionId: string;
  atMs: number;
  state: "waiting" | "open" | "unresolved";
  rows: UpcomingRow[];
  omitted: number;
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
  includeBoundary = false,
) {
  if (!spend(result)) {
    return;
  }
  const dueMs = originMs + event.atMs;
  if (
    !event.visible ||
    result.includes?.(event.id) === false ||
    dueMs < result.frame.atMs ||
    dueMs > result.horizon ||
    dueMs > endMs ||
    (dueMs === endMs && !includeBoundary)
  ) {
    return;
  }
  result.rows.push({
    active: false,
    durationMs: event.durationMs,
    eventId: event.id,
    occurrenceId: JSON.stringify([result.frame.generation, scopeId, event.id]),
    progress: 0,
    remainingMs: dueMs - result.frame.atMs,
    scopeId,
    originBasis: "scheduled",
    route: eventRoute(event),
  });
}
function optionRows(result: Projection, optionId: string, atMs: number, deadline: number) {
  const option = result.frame.document.phases.find((phase) => phase.id === optionId);
  if (option === undefined) {
    throw new Error(`Missing choice option: ${optionId}`);
  }
  const rows: UpcomingRow[] = [],
    candidate = { ...result, rows };
  const next = scheduledPhase(result.frame.document, optionId);
  const endMs = next === undefined ? deadline : atMs + next.afterMs;
  for (const event of option.events) {
    if (!event.shared) {
      append(candidate, event, atMs, endMs, JSON.stringify([optionId, atMs]), next !== undefined);
    }
  }
  result.budget = candidate.budget;
  result.limited ||= candidate.limited;
  for (const row of rows) {
    row.route = "unresolved";
  }
  rows.sort((left, right) => left.remainingMs - right.remainingMs);
  return rows;
}
function choiceState(result: Projection, optionId: string, atMs: number): Alternative["state"] {
  const option = result.frame.document.phases.find((phase) => phase.id === optionId);
  if (option === undefined) {
    throw new Error(`Missing choice option: ${optionId}`);
  }
  const windows = option.enter.map((signal) => windowBounds(signal, atMs));
  const openMs = Math.min(...windows.map(({ startMs }) => startMs));
  const closeMs = Math.max(...windows.map(({ endMs }) => endMs));
  if (result.frame.atMs < openMs) {
    return "waiting";
  }
  return result.frame.atMs < closeMs ? "open" : "unresolved";
}
function choiceRows(result: Projection, stepId: string, originMs: number, deadline: number) {
  const choice = result.frame.document.choices.find((item) => item.stepId === stepId);
  if (choice === undefined) {
    return;
  }
  for (const optionId of choice.optionIds) {
    if (!spend(result)) {
      return;
    }
    const option = result.frame.document.phases.find((phase) => phase.id === optionId);
    const expectedAtMs = option?.enter[0]?.atMs;
    if (expectedAtMs === undefined) {
      throw new Error(`Missing choice option time: ${optionId}`);
    }
    const atMs = originMs + expectedAtMs;
    if (atMs > result.horizon || atMs >= deadline) {
      continue;
    }
    result.alternatives.push({
      choiceId: choice.id,
      choiceAtMs: originMs + choice.atMs,
      optionId,
      atMs,
      omitted: 0,
      state: choiceState(result, optionId, atMs),
      rows: optionRows(result, optionId, atMs, deadline),
    });
  }
}
function loopRows(
  result: Projection,
  definition: Immutable<Loop>,
  originMs: number,
  iteration: number,
  id: string,
  endMs: number,
) {
  let current = iteration,
    origin = originMs;
  while (
    origin <= result.horizon &&
    origin < endMs &&
    (definition.count === undefined || current < definition.count)
  ) {
    if (!spend(result)) {
      return;
    }
    const scopeId = JSON.stringify([id, current]);
    for (const event of definition.events) {
      append(result, event, origin, endMs, scopeId);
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
      result.includes?.(event.id) === false ||
      dueMs > result.horizon ||
      (owner.parentId !== undefined &&
        (dueMs > deadline || (dueMs === deadline && owner.id !== closingStepScopeId))) ||
      (remainingMs < 0 && !active) ||
      (active && remainingMs + event.durationMs <= 0)
    ) {
      continue;
    }
    result.rows.push({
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
    const running = execution.status === "running" && execution.bodyId !== undefined;
    const first = running
      ? clock(frame, execution.bodyId).originMs + execution.definition.everyMs
      : clock(frame, parent.clockId).originMs + parent.offsetMs + execution.definition.startMs;
    loopRows(
      result,
      execution.definition,
      first,
      running ? execution.iteration + 1 : 0,
      execution.id,
      deadline,
    );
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
    const scopeId = JSON.stringify(["preview", phase.id, origin]);
    choiceRows(result, phase.id, origin, endMs);
    for (const event of phase.events) {
      append(result, event, origin, endMs, scopeId, true);
    }
    for (const loop of phase.loops) {
      loopRows(result, loop, origin + loop.startMs, 0, `${scopeId}/${loop.id}`, endMs);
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
  result.rows.sort((left, right) => left.remainingMs - right.remainingMs);
  const alternatives = result.alternatives.map((alternative) => ({
    ...alternative,
    rows: [] as UpcomingRow[],
  }));
  let pending = result.alternatives.map((alternative, option) => ({ alternative, option }));
  for (let index = 0; remaining > 0 && pending.length > 0; index += 1) {
    pending = pending.filter(({ alternative }) => index < alternative.rows.length);
    for (const { option, alternative } of pending) {
      const row = alternative.rows[index];
      const target = alternatives[option];
      if (row !== undefined && target !== undefined && remaining > 0) {
        target.rows.push(row);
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
    rows: result.rows.slice(0, maxRows),
    alternatives,
    truncated: reason !== undefined,
    reason,
  };
}
function project(
  frame: Immutable<Frame>,
  input: z.input<typeof optionsSchema>,
  includes?: (id: string) => boolean,
) {
  const { horizonMs, maxRows } = optionsSchema.parse(input);
  const result: Projection = {
    frame,
    rows: [],
    budget: 10_000,
    limited: false,
    horizon: frame.atMs + horizonMs,
    includes,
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
    choiceRows(result, frame.phaseId, clock(frame, activeOwner.clockId).originMs, deadline);
  }
  activeLoops(result, deadline);
  scheduledRows(result, next, deadline);
  return finish(result, maxRows);
}
const upcoming = (frame: Immutable<Frame>, maxRows: number, includes?: (id: string) => boolean) =>
  project(frame, { horizonMs: 3_600_000, maxRows }, includes).rows;
const timelineUpcoming = { project, upcoming };
export { eventRoute, timelineUpcoming };
