import { timeline } from "$src/engine/timeline/timeline";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { world } from "$src/engine/world/world";
import { partition } from "es-toolkit/array";
import { z } from "zod";

import { sessionState } from "./session-state";

type Session = ReturnType<typeof sessionState.create>;
type PendingAlert = Session["pending"][number];

type Alert = Session["alerts"][number];
type Entry = Session["timeline"]["entries"][number];
type Trigger = Session["encounter"]["timelineTriggers"][number];
type DeliveryQueue = {
  deferred: Session["deferred"];
  due: PendingAlert[];
  fired: Set<string>;
  pending: PendingAlert[];
};

const { createAlert } = sessionState,
  entryAvailable = (entry: Entry, session: Session): boolean =>
    (entry.requiresPlayer !== true || typeof session.playerName !== "undefined") &&
    (typeof entry.roles === "undefined" ||
      (typeof session.role !== "undefined" && entry.roles.includes(session.role))),
  // Keep failures from authored predicates separate from a valid false result.
  checkPredicate = (
    castGuard: NonNullable<PendingAlert["castGuard"]>,
    context: Session["context"],
    queries: ReturnType<typeof world.queries>,
  ): boolean | "invalidResult" | "exception" => {
    try {
      const result = z.boolean().safeParse(castGuard.test(castGuard.event, context, queries));
      if (result.success) {
        return result.data;
      }
      return "invalidResult" as const;
    } catch {
      return "exception" as const;
    }
  },
  guardAlert = (
    alert: PendingAlert,
    context: Session["context"],
    queries: ReturnType<typeof world.queries>,
  ): Alert | false | "invalidResult" | "exception" => {
    if (typeof alert.castGuard === "undefined") {
      return alert;
    }
    const result = checkPredicate(alert.castGuard, context, queries);
    if (result !== true) {
      return result;
    }
    const output = Object.assign({}, alert);
    delete output.castGuard;
    return output;
  },
  guardDueAlerts = (
    due: PendingAlert[],
    session: Session,
  ): Pick<Session, "alerts" | "contentFailures"> => {
    const contentFailures = session.contentFailures.slice();
    if (!due.some((alert) => typeof alert.castGuard !== "undefined")) {
      return { alerts: due, contentFailures };
    }
    const queries = world.queries(session.world, session.elapsedMs),
      alerts: Alert[] = [];
    for (const alert of due) {
      const result = guardAlert(alert, session.context, queries);
      if (typeof result === "string") {
        contentFailures.push(
          Object.freeze({ hook: "castGuard", messageKey: alert.messageKey, reason: result }),
        );
      } else if (result !== false) {
        alerts.push(result);
      }
    }
    return { alerts, contentFailures };
  },
  scheduleCue = (
    queue: DeliveryQueue,
    cue: { dueMs: number; entry: Entry; trigger: Trigger },
    session: Session,
  ): void => {
    const { entry, trigger } = cue,
      scheduledMs =
        typeof trigger.delayMs === "undefined" ? cue.dueMs : session.elapsedMs + trigger.delayMs;
    if (!Number.isSafeInteger(scheduledMs)) {
      throw new RangeError("Alert time is outside the safe integer range");
    }
    const alert = createAlert(scheduledMs, trigger.messageKey, trigger);
    if (entry.requiresPlayer === true && typeof session.playerName !== "undefined") {
      alert.values = { player: session.playerName };
    }
    if (typeof trigger.waitMs !== "undefined" && typeof trigger.elapsedValueKey !== "undefined") {
      queue.deferred.push({
        alert,
        elapsedValueKey: trigger.elapsedValueKey,
        waitMs: trigger.waitMs,
      });
    } else {
      const destination = scheduledMs <= session.elapsedMs ? queue.due : queue.pending;
      destination.push(alert);
    }
  },
  collectTimelineCues = (queue: DeliveryQueue, session: Session, previous: Session): void => {
    const origin = session.timeline.originMs;
    if (typeof origin === "undefined") {
      return;
    }
    const originChanged = origin !== previous.timeline.originMs,
      collect = (trigger: Trigger, entry: Entry, key: string): void => {
        if (entry.id !== trigger.entryId || !entryAvailable(entry, session)) {
          return;
        }
        const dueMs = origin + entry.offsetMs - trigger.beforeMs;
        if (!Number.isSafeInteger(dueMs)) {
          throw new RangeError("Timeline alert time is outside the safe integer range");
        }
        if (queue.fired.has(key) || dueMs > session.elapsedMs) {
          return;
        }
        // Preserve the fired identity even when a clock jump skips delivery.
        queue.fired.add(key);
        if (originChanged ? dueMs === session.elapsedMs : dueMs > previous.elapsedMs) {
          scheduleCue(queue, { dueMs, entry, trigger }, session);
        }
      };
    for (const [triggerIndex, trigger] of session.encounter.timelineTriggers.entries()) {
      for (const [entryIndex, entry] of session.timeline.entries.entries()) {
        collect(trigger, entry, `${triggerIndex}:${entryIndex}`);
      }
    }
  },
  completeWait = (
    item: Session["deferred"][number],
    elapsedMs: number,
    startedMs: number,
  ): Alert => {
    const alert = createAlert(elapsedMs, item.alert.messageKey, item.alert, item.alert.instruction);
    alert.values = Object.assign({}, item.alert.values, {
      [item.elapsedValueKey]: elapsedMs - startedMs,
    });
    return alert;
  },
  advanceWaits = (queue: DeliveryQueue, elapsedMs: number): Session["deferred"] => {
    const remaining: Session["deferred"] = [];
    for (const item of queue.deferred) {
      if (typeof item.startedMs === "undefined" && item.alert.dueMs <= elapsedMs) {
        // Measure the wait from the clock value at which its delayed work starts.
        remaining.push(Object.assign({}, item, { startedMs: elapsedMs }));
      } else if (
        typeof item.startedMs !== "undefined" &&
        elapsedMs - item.startedMs >= item.waitMs
      ) {
        queue.due.push(completeWait(item, elapsedMs, item.startedMs));
      } else {
        remaining.push(item);
      }
    }
    return remaining;
  },
  deliver = (session: Session, previous: Session): Session => {
    const [due, pending] = partition(session.pending, (alert) => alert.dueMs <= session.elapsedMs),
      queue = {
        deferred: session.deferred.slice(),
        due,
        fired: new Set(session.timelineFired),
        pending,
      };
    collectTimelineCues(queue, session, previous);
    const deferred = advanceWaits(queue, session.elapsedMs);
    // The filtered array is new, so sorting does not change the prior session.
    due.sort(
      (left, right) =>
        left.dueMs - right.dueMs ||
        (left.authorOrder?.sequence ?? -1) - (right.authorOrder?.sequence ?? -1) ||
        (left.authorOrder?.order ?? -1) - (right.authorOrder?.order ?? -1),
    );
    return Object.assign({}, session, guardDueAlerts(due, session), {
      deferred,
      pending,
      timelineFired: Array.from(queue.fired),
    });
  },
  upcoming = (
    session: Session,
    limit = Number.MAX_SAFE_INTEGER,
  ): (ReturnType<typeof timeline.upcoming>[number] & {
    values?: Record<string, string> | undefined;
  })[] => {
    if (typeof session.structured !== "undefined") {
      return timelineRuntime.upcoming(session.structured.frame, limit).map((row) => {
        if (row.active) {
          return {
            active: true,
            id: row.eventId,
            progress: row.progress,
            remainingMs: row.remainingMs,
          };
        }
        return { id: row.eventId, remainingMs: row.remainingMs };
      });
    }
    return (
      timeline
        .upcoming(
          Object.assign({}, session.timeline, {
            entries: session.timeline.entries.filter((entry) => entryAvailable(entry, session)),
          }),
          session.elapsedMs,
          limit,
        )
        // Keep timeline query results immutable while adding player-specific values.
        .map((entry) => {
          if (entry.requiresPlayer === true && typeof session.playerName !== "undefined") {
            return Object.assign({}, entry, { values: { player: session.playerName } });
          }
          return entry;
        })
    );
  },
  delivery = { checkPredicate, deliver, upcoming };

export { delivery };
