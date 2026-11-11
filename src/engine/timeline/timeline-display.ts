import type { Immutable } from "immer";

import { timelinePlan } from "./timeline-plan";
import { timelineRuntime } from "./timeline-runtime";
import { eventRoute } from "./timeline-upcoming";

type Frame = ReturnType<typeof timelineRuntime.create>;
type Event = Frame["document"]["events"][number];

const documentEvents = new WeakMap<Frame["document"], ReadonlyMap<string, Event>>();

// Runtime documents are immutable; cache definitions, while clocks and visible rows remain per-frame.
function eventDefinitions(document: Frame["document"]): ReadonlyMap<string, Event> {
  let events = documentEvents.get(document);
  if (events === undefined) {
    events = new Map(timelinePlan.definitions(document).map((event) => [event.id, event]));
    documentEvents.set(document, events);
  }
  return events;
}
type Branch = Frame["branches"][number];
type EventRow = {
  originBasis: "observed" | "scheduled" | "unknown";
  route: "common" | "selected" | "unresolved";
  kind: "event";
  id: string;
  eventId: string;
  name: string;
  icon?: Event["icon"];
  remainingMs: number;
  durationMs: number;
  active: boolean;
  relative: boolean;
  group?: string;
  choiceId?: string;
};
type Marker = {
  kind: "choice" | "merge" | "loop" | "truncated" | "error" | "waiting";
  id: string;
  iteration?: number;
  relative?: boolean;
  group?: string;
  choiceId?: string;
  optionIndex?: number;
  unresolved?: boolean;
  omitted?: number;
};
type DisplayRow = EventRow | Marker;
type Group = { atMs: number; rows: DisplayRow[]; loop?: Frame["loops"][number] | undefined };

const eventRow = (
    event: Immutable<Event>,
    id: string,
    remainingMs: number,
    relative: boolean,
    active = false,
  ): EventRow => ({
    originBasis: relative ? "unknown" : "observed",
    route: eventRoute(event, relative),
    kind: "event",
    id,
    eventId: event.id,
    name: event.name,
    icon: event.icon,
    remainingMs,
    durationMs: event.durationMs,
    active,
    relative,
  }),
  latestChoice = (frame: Frame, branchId: string) => {
    for (let index = frame.history.length - 1; index >= 0; index -= 1) {
      const choice = frame.history[index];
      if (choice?.branchId === branchId) {
        return choice.optionId;
      }
    }
    return undefined;
  },
  origin = (frame: Frame, scopeId: string) => {
    const owner = frame.scopes.find(({ id }) => id === scopeId),
      clock = frame.clocks.find(({ id }) => id === owner?.clockId);
    if (owner === undefined || clock === undefined) {
      throw new Error("Missing timeline display clock");
    }
    return clock.originMs + owner.offsetMs;
  },
  owningLoop = (frame: Frame, scopeId: string, eventId?: string) => {
    let current: string | undefined = scopeId;
    while (current !== undefined) {
      const loop = frame.loops.find((candidate) => candidate.bodyId === current);
      if (loop !== undefined) {
        return loop;
      }
      current = frame.scopes.find(({ id }) => id === current)?.parentId;
    }
    // Next-iteration previews have no scope yet; their event IDs are unique in the document.
    return frame.loops.find((loop) => loop.definition.events.some(({ id }) => id === eventId));
  },
  candidateRows = (
    frame: Frame,
    branch: Branch,
    includes: (id: string) => boolean,
  ): DisplayRow[] => {
    if (branch.status !== "waiting" && branch.status !== "open") {
      return [];
    }
    const rows: DisplayRow[] = [];
    for (const option of branch.definition.options) {
      if (
        !option.requires.every(([branchId, optionId]) => latestChoice(frame, branchId) === optionId)
      ) {
        continue;
      }
      for (const event of option.events) {
        if (event.visible && includes(event.id)) {
          rows.push(
            Object.assign(
              eventRow(event, `${branch.id}:${option.id}:${event.id}`, event.atMs, true),
              { group: option.id },
            ),
          );
        }
      }
    }
    if (rows.length > 0) {
      rows.unshift({ kind: "choice", id: `choice:${branch.id}` });
    }
    return rows;
  },
  branchGroups = (frame: Frame, includes: (id: string) => boolean): Group[] => {
    const groups: Group[] = [];
    for (const branch of frame.branches) {
      if (branch.status === "merged") {
        continue;
      }
      const rows = candidateRows(frame, branch, includes),
        mergeAvailable =
          branch.definition.merge?.when.some(
            (signal) =>
              signal.atMs === undefined ||
              signal.afterMs === undefined ||
              frame.atMs < origin(frame, branch.scopeId) + signal.atMs + signal.afterMs,
          ) ?? false,
        merged =
          (mergeAvailable
            ? branch.definition.merge?.events.filter((event) => event.visible && includes(event.id))
            : []) ?? [];
      if (merged.length > 0) {
        rows.push({ kind: "merge", id: `merge:${branch.id}`, relative: true });
        for (const event of merged) {
          rows.push(eventRow(event, `${branch.id}:merge:${event.id}`, event.atMs, true));
        }
      }
      if (rows.length > 0) {
        const anchor =
          branch.status === "selected" ? branch.definition.closeMs : branch.definition.openMs;
        groups.push({
          atMs: origin(frame, branch.scopeId) + anchor,
          rows,
          loop: owningLoop(frame, branch.scopeId),
        });
      }
    }
    return groups;
  },
  alternativeRows = (
    alternative: ReturnType<typeof timelineRuntime.project>["alternatives"][number],
    optionIndex: number,
    definitions: ReadonlyMap<string, Event>,
  ): DisplayRow[] => {
    const instance = JSON.stringify([alternative.choiceId, alternative.choiceAtMs]);
    const rows: DisplayRow[] = [
      {
        kind: "choice",
        id: `${instance}:${alternative.optionId}`,
        group: alternative.optionId,
        choiceId: instance,
        optionIndex,
        unresolved: alternative.state === "unresolved",
      },
    ];
    for (const candidate of alternative.rows) {
      const event = definitions.get(candidate.eventId);
      if (event === undefined) {
        throw new Error("Missing choice event");
      }
      rows.push({
        ...eventRow(event, candidate.occurrenceId, candidate.remainingMs, false),
        group: alternative.optionId,
        choiceId: instance,
        originBasis: "scheduled" as const,
        route: "unresolved" as const,
      });
    }
    if (alternative.omitted > 0) {
      rows.push({
        kind: "truncated",
        id: `${instance}:${alternative.optionId}:omitted`,
        choiceId: instance,
        group: alternative.optionId,
        omitted: alternative.omitted,
      });
    }
    return rows;
  },
  addChoiceGroups = (
    frame: Frame,
    projection: ReturnType<typeof timelineRuntime.project>,
    groups: Group[],
    definitions: ReadonlyMap<string, Event>,
  ) => {
    const choices = new Map<string, DisplayRow[]>();
    for (const alternative of projection.alternatives) {
      const instance = JSON.stringify([alternative.choiceId, alternative.choiceAtMs]);
      const rows: DisplayRow[] = choices.get(instance) ?? [];
      const index = rows.filter((row) => row.kind === "choice").length + 1;
      rows.push(...alternativeRows(alternative, index, definitions));
      choices.set(instance, rows);
    }
    for (const [id, rows] of choices) {
      const candidates = rows.filter((row) => row.kind === "event");
      if (candidates.length > 0) {
        groups.push({
          atMs: frame.atMs + Math.min(...candidates.map((row) => row.remainingMs)),
          rows,
        });
        const alternative = projection.alternatives.find(
          (option) => JSON.stringify([option.choiceId, option.choiceAtMs]) === id,
        );
        const topology = frame.document.choices.find(
          (choice) => choice.id === alternative?.choiceId,
        );
        const successor = frame.document.phases.find((phase) =>
          phase.after.some((after) => after.from === topology?.stepId),
        );
        const joined = groups.find(
          (group) =>
            group.atMs > frame.atMs + Math.min(...candidates.map((row) => row.remainingMs)) &&
            group.rows.some(
              (row) =>
                row.kind === "event" &&
                successor?.events.some((event) => event.id === row.eventId) === true,
            ),
        );
        joined?.rows.unshift({ kind: "merge", id: `merge:${id}`, relative: false });
      }
    }
  },
  scheduledGroups = (frame: Frame, includes: (id: string) => boolean): Group[] => {
    const definitions = eventDefinitions(frame.document);
    const groups: Group[] = [],
      seen = new Set<string>();
    const projection = timelineRuntime.project(
      frame,
      { horizonMs: 3_600_000, maxRows: 10_000 },
      includes,
    );
    for (const row of projection.rows) {
      const event = definitions.get(row.eventId);
      if (event === undefined) {
        throw new Error("Missing timeline display definition");
      }
      const merge = frame.branches.find(
          (candidate) => candidate.status === "merged" && candidate.childId === row.scopeId,
        ),
        rows: DisplayRow[] = [];
      if (merge !== undefined && !seen.has(merge.id)) {
        rows.push({ kind: "merge", id: `merge:${merge.id}`, relative: false });
        seen.add(merge.id);
      }
      rows.push({
        ...eventRow(event, row.occurrenceId, row.remainingMs, false, row.active),
        originBasis: row.originBasis,
        route: row.route,
      });
      groups.push({
        atMs: frame.atMs + row.remainingMs,
        rows,
        loop: owningLoop(frame, row.scopeId, row.eventId),
      });
    }
    addChoiceGroups(frame, projection, groups, definitions);
    if (projection.truncated) {
      groups.push({ atMs: Infinity, rows: [{ kind: "truncated", id: "projection-truncated" }] });
    }
    return groups;
  },
  timelineDisplay = (
    frame: Frame,
    includes: (id: string) => boolean = () => true,
  ): DisplayRow[] => {
    if (!frame.running) {
      return frame.awaitingSync ? [{ kind: "waiting", id: "awaiting-sync" }] : [];
    }
    if (frame.timelineError !== undefined) {
      return [{ kind: "error", id: frame.timelineError.id }];
    }
    const groups = [...scheduledGroups(frame, includes), ...branchGroups(frame, includes)],
      seen = new Set<string>();
    // Sort only presentation groups; previews must not create scopes or dispatch cues.
    groups.sort((left, right) => left.atMs - right.atMs);
    return groups.flatMap(({ rows, loop }) => {
      if (loop === undefined || seen.has(loop.id)) {
        return rows;
      }
      seen.add(loop.id);
      rows.unshift({ kind: "loop", id: `loop:${loop.id}`, iteration: loop.iteration + 1 });
      return rows;
    });
  };

export { timelineDisplay };
export type { DisplayRow };
