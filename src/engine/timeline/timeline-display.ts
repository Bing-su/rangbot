import type { Immutable } from "immer";

import { timelinePlan } from "./timeline-plan";
import { timelineRuntime } from "./timeline-runtime";
import { timelineState } from "./timeline-state";
import { eventRoute, timelineUpcoming } from "./timeline-upcoming";

type Frame = ReturnType<typeof timelineRuntime.create>;
type Event = Frame["document"]["events"][number];

type Projection = ReturnType<typeof timelineUpcoming.forDisplay>;
type Alternative = Projection["alternatives"][number];
type ChoiceDefinition = Frame["document"]["choices"][number];
type Branch = Frame["branches"][number];
type EventRow = {
  originBasis: "observed" | "scheduled" | "unknown";
  route: "common" | "selected" | "unresolved";
  kind: "event";
  id: string;
  eventId: string;
  name: string;
  icon?: Event["icon"];
  displayGroup?: string;
  loopMember?: boolean;
  audience?: Event["audience"];
  importance?: Event["importance"];
  timing?: Event["timing"];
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
  totalIterations?: number | undefined;
  loopPreview?: boolean;
  relative?: boolean;
  group?: string;
};
type ChoiceOption = {
  name: string | undefined;
  id: string;
  number: number;
  unresolved: boolean;
  actions: EventRow[];
  omitted: number;
};
type Choice = {
  kind: "choice";
  id: string;
  selectionId?: string | undefined;
  options: ChoiceOption[];
};
type DisplayRow = EventRow | Choice | Marker;
type ForecastChoice = {
  choice: Choice;
  scopeId: string;
  joinScopeId: string | undefined;
  atMs: number;
};
type Group = {
  atMs: number;
  rows: DisplayRow[];
  scopeId?: string;
  loop?: Projection["rows"][number]["loop"];
};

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
    audience: event.audience,
    importance: event.importance,
    timing: event.timing,
    remainingMs,
    durationMs: event.durationMs,
    active,
    relative,
  }),
  origin = (frame: Frame, scopeId: string) => {
    const owner = frame.scopes.find(({ id }) => id === scopeId),
      clock = frame.clocks.find(({ id }) => id === owner?.clockId);
    if (owner === undefined || clock === undefined) {
      throw new Error("Missing timeline display clock");
    }
    return clock.originMs + owner.offsetMs;
  },
  owningLoop = (frame: Frame, scopeId: string) => {
    let current: string | undefined = scopeId;
    while (current !== undefined) {
      const loop = frame.loops.find((candidate) => candidate.bodyId === current);
      if (loop !== undefined) {
        return timelineUpcoming.loopMarker(loop);
      }
      current = frame.scopes.find(({ id }) => id === current)?.parentId;
    }
    return undefined;
  },
  branchChoice = (frame: Frame, branch: Branch): Choice | undefined => {
    if (branch.status !== "waiting" && branch.status !== "open") {
      return undefined;
    }
    const options: ChoiceOption[] = [];
    for (const [index, option] of branch.definition.options.entries()) {
      if (
        !option.requires.every(
          ([branchId, optionId]) => timelineState.latestOptionId(frame, branchId) === optionId,
        )
      ) {
        continue;
      }
      const actions = option.events
        .filter((event) => event.visible)
        .map((event) => eventRow(event, `${branch.id}:${option.id}:${event.id}`, event.atMs, true));
      if (actions.length > 0) {
        options.push({
          id: option.id,
          name: option.name,
          number: index + 1,
          unresolved: true,
          actions,
          omitted: 0,
        });
      }
    }
    return options.length === 0
      ? undefined
      : { kind: "choice", id: `branch:${branch.id}`, selectionId: branch.id, options };
  },
  branchGroups = (frame: Frame): Group[] => {
    const groups: Group[] = [];
    for (const branch of frame.branches) {
      if (branch.status === "merged") {
        continue;
      }
      const choice = branchChoice(frame, branch);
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
            ? branch.definition.merge?.events.filter((event) => event.visible)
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
  forecastOption = (
    alternative: Alternative,
    definition: ChoiceDefinition | undefined,
    definitions: ReadonlyMap<string, Event>,
  ): ChoiceOption => {
    const index = definition?.options.findIndex((option) => option.id === alternative.optionId);
    if (index === undefined || index < 0) {
      throw new Error("Missing choice option");
    }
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
    return {
      id: alternative.optionId,
      name: definition?.options[index]?.name,
      number: index + 1,
      actions,
      unresolved: alternative.state === "unresolved",
      omitted: alternative.omitted,
    };
  },
  forecastChoices = (
    frame: Frame,
    projection: Projection,
    definitions: ReadonlyMap<string, Event>,
  ) => {
    const choices = new Map<string, ForecastChoice>();
    const topology = new Map(frame.document.choices.map((choice) => [choice.id, choice]));
    for (const alternative of projection.alternatives) {
      if (alternative.rows.length === 0) {
        continue;
      }
      const { choiceId, choiceAtMs, scopeId, joinScopeId, current } = alternative;
      const id = JSON.stringify([choiceId, choiceAtMs]);
      let forecast = choices.get(id);
      if (forecast === undefined) {
        forecast = {
          scopeId,
          joinScopeId,
          atMs: Infinity,
          choice: { kind: "choice", id, selectionId: current ? choiceId : undefined, options: [] },
        };
        choices.set(id, forecast);
      }
      const option = forecastOption(alternative, topology.get(choiceId), definitions);
      forecast.choice.options.push(option);
      for (const action of option.actions) {
        forecast.atMs = Math.min(forecast.atMs, frame.atMs + action.remainingMs);
      }
    }
    return [...choices.values()];
  },
  addChoiceGroups = (
    frame: Frame,
    projection: Projection,
    groups: Group[],
    definitions: ReadonlyMap<string, Event>,
  ) => {
    const pending = forecastChoices(frame, projection, definitions);
    if (pending.length === 0) {
      return;
    }
    const firstByScope = new Map<string, Group>();
    const remember = (group: Group) => {
      if (group.scopeId === undefined) {
        return;
      }
      const first = firstByScope.get(group.scopeId);
      if (first === undefined || group.atMs < first.atMs) {
        firstByScope.set(group.scopeId, group);
      }
    };
    for (const group of groups) {
      remember(group);
    }
    // Resolve successors first: another choice may be the first visible item after a join.
    for (let item = pending.pop(); item !== undefined; item = pending.pop()) {
      const { choice, scopeId, joinScopeId, atMs } = item;
      const group: Group = { atMs, scopeId, rows: [choice] };
      const joined = joinScopeId === undefined ? undefined : firstByScope.get(joinScopeId);
      if (joined === undefined) {
        groups.push(group);
      } else {
        // Preserve outgoing candidates before the merge when display times tie.
        group.atMs = Math.min(atMs, joined.atMs);
        joined.rows.unshift({ kind: "merge", id: `merge:${choice.id}`, relative: false });
        groups.splice(groups.indexOf(joined), 0, group);
      }
      remember(group);
    }
  },
  scheduledGroups = (frame: Frame, projection: Projection): Group[] => {
    const definitions = timelinePlan.byId(frame.document);
    const groups: Group[] = [],
      seen = new Set<string>();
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
      const loop = row.loop ?? owningLoop(frame, row.scopeId);
      rows.push({
        ...eventRow(event, row.occurrenceId, row.remainingMs, false, row.active),
        ...(event.displayGroup === undefined
          ? undefined
          : {
              displayGroup: JSON.stringify([row.scopeId, event.displayGroup]),
            }),
        originBasis: row.originBasis,
        route: row.route,
        loopMember: loop !== undefined,
      });
      groups.push({
        atMs: frame.atMs + row.remainingMs,
        scopeId: row.previewPhaseScopeId ?? row.scopeId,
        rows,
        loop,
      });
    }
    addChoiceGroups(frame, projection, groups, definitions);
    if (projection.truncated) {
      groups.push({ atMs: Infinity, rows: [{ kind: "truncated", id: "projection-truncated" }] });
    }
    return groups;
  },
  timelineDisplay = (frame: Frame, projection?: Projection): DisplayRow[] => {
    if (!frame.running) {
      return frame.awaitingSync ? [{ kind: "waiting", id: "awaiting-sync" }] : [];
    }
    if (frame.timelineError !== undefined) {
      return [{ kind: "error", id: frame.timelineError.id }];
    }
    const groups = [
        ...scheduledGroups(frame, projection ?? timelineUpcoming.forDisplay(frame)),
        ...branchGroups(frame),
      ],
      seen = new Set<string>();
    // Sort only presentation groups; previews must not create scopes or dispatch cues.
    groups.sort((left, right) => left.atMs - right.atMs);
    return groups.flatMap(({ rows, loop }) => {
      if (loop === undefined || seen.has(loop.id)) {
        return rows;
      }
      seen.add(loop.id);
      const afterMerges = rows.findIndex((row) => row.kind !== "merge");
      rows.splice(afterMerges === -1 ? rows.length : afterMerges, 0, {
        kind: "loop",
        id: `loop:${loop.id}`,
        iteration: loop.iteration + 1,
        totalIterations: loop.total,
        loopPreview: loop.scheduled,
      });
      return rows;
    });
  };

export { timelineDisplay };
