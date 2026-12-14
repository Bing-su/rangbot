import type { Immutable } from "immer";

import { timelinePlan } from "./timeline-plan";
import { type Event, type Frame, timelineState } from "./timeline-state";

const historyMs = 2000;

function completion(
  frame: Immutable<Frame>,
  occurrence: Immutable<Frame["occurrences"][number]>,
): Frame["closedCompletions"][number] | undefined {
  const { definition, points, id } = occurrence;
  if (
    !definition.visible ||
    !points.some(
      (point) =>
        point.beforeMs === 0 && point.bindingId === undefined && point.status === "emitted",
    )
  ) {
    return undefined;
  }
  const atMs = timelineState.dueTime(frame, occurrence) + definition.durationMs;
  if (atMs > frame.atMs || frame.atMs - atMs >= historyMs) {
    return undefined;
  }
  return { id, eventId: definition.id, atMs };
}

type RecentEvent = {
  id: string;
  eventId: string;
  name: string;
  audience: Event["audience"];
  age: number;
};

// Open scopes still follow clock corrections. Only freeze the time when the scope closes.
function recentCompletions(frame: Immutable<Frame>): RecentEvent[] {
  const result = [...frame.closedCompletions];
  for (const occurrence of frame.occurrences) {
    const item = completion(frame, occurrence);
    if (item !== undefined) {
      result.push(item);
    }
  }
  const events = timelinePlan.byId(frame.document);
  return result.map(({ id, eventId, atMs }) => {
    const event = events.get(eventId);
    if (event === undefined) {
      throw new Error("Missing completed timeline event");
    }
    return { id, eventId, name: event.name, audience: event.audience, age: frame.atMs - atMs };
  });
}

export { completion, historyMs, recentCompletions };
