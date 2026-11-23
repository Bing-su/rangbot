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
};
type Marker = {
  kind: "merge" | "loop" | "truncated" | "error" | "waiting";
  id: string;
  iteration?: number;
  relative?: boolean;
  group?: string;
};
type ChoiceOption = {
  id: string;
  unresolved: boolean;
  actions: EventRow[];
  omitted: number;
};
type Choice = { kind: "choice"; id: string; options: ChoiceOption[] };
type DisplayRow = EventRow | Choice | Marker;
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
  branchChoice = (
    frame: Frame,
    branch: Branch,
    includes: (id: string) => boolean,
  ): Choice | undefined => {
    if (branch.status !== "waiting" && branch.status !== "open") {
      return undefined;
    }
    const options: ChoiceOption[] = [];
    for (const option of branch.definition.options) {
      if (
        !option.requires.every(([branchId, optionId]) => latestChoice(frame, branchId) === optionId)
      ) {
        continue;
      }
      const actions = option.events
        .filter((event) => event.visible && includes(event.id))
        .map((event) => eventRow(event, `${branch.id}:${option.id}:${event.id}`, event.atMs, true));
      if (actions.length > 0) {
        options.push({ id: option.id, unresolved: true, actions, omitted: 0 });
      }
    }
    return options.length === 0
      ? undefined
      : { kind: "choice", id: `branch:${branch.id}`, options };
  },
  branchGroups = (frame: Frame, includes: (id: string) => boolean): Group[] => {
    const groups: Group[] = [];
    for (const branch of frame.branches) {
      if (branch.status === "merged") {
        continue;
      }
      const choice = branchChoice(frame, branch, includes);
      const rows: DisplayRow[] = choice === undefined ? [] : [choice];
      const mergeAvailable =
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
        const group = `merge:${branch.id}`;
        rows.push({ kind: "merge", id: group, group, relative: true });
        for (const event of merged) {
          rows.push({ ...eventRow(event, `${group}:${event.id}`, event.atMs, true), group });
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
  addChoiceGroups = (
    frame: Frame,
    projection: ReturnType<typeof timelineRuntime.project>,
    groups: Group[],
    definitions: ReadonlyMap<string, Event>,
  ) => {
    const choices = new Map<string, { definitionId: string; options: ChoiceOption[] }>();
    for (const alternative of projection.alternatives) {
      const instance = JSON.stringify([alternative.choiceId, alternative.choiceAtMs]);
      const choice = choices.get(instance) ?? { definitionId: alternative.choiceId, options: [] };
      const actions = alternative.rows.map((candidate): EventRow => {
        const event = definitions.get(candidate.eventId);
        if (event === undefined) {
          throw new Error("Missing choice event");
        }
        return {
          ...eventRow(event, candidate.occurrenceId, candidate.remainingMs, false),
          originBasis: "scheduled",
          route: "unresolved",
        };
      });
      if (actions.length > 0) {
        choice.options.push({
          id: alternative.optionId,
          actions,
          unresolved: alternative.state === "unresolved",
          omitted: alternative.omitted,
        });
        choices.set(instance, choice);
      }
    }
    for (const [id, { definitionId, options }] of choices) {
      const atMs =
        frame.atMs +
        Math.min(
          ...options.flatMap(({ actions }) => actions.map(({ remainingMs }) => remainingMs)),
        );
      groups.push({ atMs, rows: [{ kind: "choice", id, options }] });
      const topology = frame.document.choices.find((choice) => choice.id === definitionId);
      const successor = frame.document.phases.find((phase) =>
        phase.after.some((after) => after.from === topology?.stepId),
      );
      const joined = groups.find(
        (group) =>
          group.atMs > atMs &&
          group.rows.some(
            (row) =>
              row.kind === "event" &&
              successor?.events.some((event) => event.id === row.eventId) === true,
          ),
      );
      joined?.rows.unshift({ kind: "merge", id: `merge:${id}`, relative: false });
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
export type { EventRow };
