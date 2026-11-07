import { timelineDisplay } from "$src/engine/timeline/timeline-display";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { partition } from "es-toolkit/array";

import type { sessionState } from "./session-state";
import { timelineAudience } from "./timeline-audience";

type Session = ReturnType<typeof sessionState.create>;
type TimelineRow = {
  active?: true;
  id: string;
  progress?: number;
  remainingMs: number;
  values?: { player: string };
};

const deliver = (session: Session): Session => {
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
    const rows = timelineRuntime.upcoming(
      session.structured.frame,
      limit,
      (id) => timelineAudience(session, id) !== false,
    );
    return rows.map((row) => {
      const audience = timelineAudience(session, row.eventId),
        projected: TimelineRow = { id: row.eventId, remainingMs: row.remainingMs };
      if (audience !== false && audience !== undefined) {
        projected.values = audience;
      }
      if (row.active) {
        projected.active = true;
        projected.progress = row.progress;
      }
      return projected;
    });
  },
  display = (session: Session) =>
    session.structured === undefined
      ? []
      : timelineDisplay(
          session.structured.frame,
          (id) => timelineAudience(session, id) !== false,
        ).map((row) => {
          if (row.kind !== "event") {
            return row;
          }
          const values = timelineAudience(session, row.eventId);
          return Object.assign({}, row, { values: values === false ? undefined : values });
        }),
  delivery = { deliver, upcoming, display };

export { delivery };
