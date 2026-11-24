import { timelineDisplay } from "$src/engine/timeline/timeline-display";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import type { UpcomingRow } from "$src/engine/timeline/timeline-state";
import { partition } from "es-toolkit/array";

import type { sessionState } from "./session-state";

type Session = ReturnType<typeof sessionState.create>;
type TimelineRow = {
  active?: true;
  id: string;
  progress?: number;
  remainingMs: number;
};

const upcomingRow = (row: UpcomingRow): TimelineRow => {
    const result: TimelineRow = { id: row.eventId, remainingMs: row.remainingMs };
    if (row.active) {
      result.active = true;
      result.progress = row.progress;
    }
    return result;
  },
  deliver = (session: Session): Session => {
    const [due, pending] = partition(session.pending, (alert) => alert.dueMs <= session.elapsedMs);
    // The filtered array is new, so sorting does not change the prior session.
    due.sort(
      (left, right) =>
        left.dueMs - right.dueMs ||
        (left.authorOrder?.sequence ?? -1) - (right.authorOrder?.sequence ?? -1) ||
        (left.authorOrder?.order ?? -1) - (right.authorOrder?.order ?? -1),
    );
    return { ...session, alerts: due, pending };
  },
  upcoming = (session: Session, limit = Number.MAX_SAFE_INTEGER): TimelineRow[] => {
    if (session.structured === undefined) {
      return [];
    }
    const rows = timelineRuntime.upcoming(session.structured.frame, limit);
    return rows.map(upcomingRow);
  },
  display = (session: Session) =>
    session.structured === undefined ? [] : timelineDisplay(session.structured.frame),
  delivery = { deliver, upcoming, display, upcomingRow };

export { delivery };
