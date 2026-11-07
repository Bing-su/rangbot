import type { Immutable } from "immer";

import { timelineRuntime } from "./timeline-runtime";

type Frame = ReturnType<typeof timelineRuntime.create>;
type Event = Frame["document"]["events"][number];
type Branch = Frame["branches"][number];
type EventRow = {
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
  kind: "choice" | "merge" | "loop";
  id: string;
  iteration?: number;
  relative?: boolean;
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
  scheduledGroups = (frame: Frame, includes: (id: string) => boolean): Group[] => {
    const definitions = new Map(
      frame.occurrences.map((occurrence) => [occurrence.definition.id, occurrence.definition]),
    );
    for (const loop of frame.loops) {
      for (const event of loop.definition.events) {
        definitions.set(event.id, event);
      }
    }
    const groups: Group[] = [],
      seen = new Set<string>();
    for (const row of timelineRuntime.upcoming(frame, Number.MAX_SAFE_INTEGER, includes)) {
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
      rows.push(eventRow(event, row.occurrenceId, row.remainingMs, false, row.active));
      groups.push({
        atMs: frame.atMs + row.remainingMs,
        rows,
        loop: owningLoop(frame, row.scopeId, row.eventId),
      });
    }
    return groups;
  },
  timelineDisplay = (
    frame: Frame,
    includes: (id: string) => boolean = () => true,
  ): DisplayRow[] => {
    if (!frame.running) {
      return [];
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
