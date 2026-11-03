import type { LogEvent } from "$src/engine/log/log-event";
import { world } from "$src/engine/world/world";
import type { z } from "zod";

import { sessionSchemas as schemas } from "./session-schema";
import { sessionState } from "./session-state";

type Session = ReturnType<typeof sessionState.create>;
type GameLogEvent = Extract<LogEvent, { kind: "gameLog" }>;
type ChatTrigger = z.output<typeof schemas.chatTriggerSchema>;

const validateValues = (result: unknown) => {
    if (result !== undefined) {
      const parsed = schemas.valuesSchema.safeParse(result);
      if (parsed.success) {
        return { values: parsed.data };
      }
      return "invalidResult" as const;
    }
    return undefined;
  },
  resolveChat = (trigger: ChatTrigger, session: Session, log: GameLogEvent) => {
    if (trigger.resolve !== undefined) {
      const player = Object.freeze({
        job: session.job,
        name: session.playerName,
        playerId: session.playerId,
      });
      try {
        const observations = Object.freeze({
          player,
          world: world.queries(session.world, session.elapsedMs),
        });
        return validateValues(trigger.resolve(session.context, Object.freeze(log), observations));
      } catch {
        return "exception" as const;
      }
    }
    return { values: undefined };
  },
  scheduleAlert = (trigger: ChatTrigger, elapsedMs: number) => {
    const dueMs = elapsedMs + trigger.delayMs;
    if (!Number.isSafeInteger(dueMs)) {
      throw new RangeError("Alert time is outside the safe integer range");
    }
    return sessionState.createAlert(dueMs, trigger.messageKey, trigger);
  },
  countMatch = (counters: Map<string, number>, key: string) => {
    const count = (counters.get(key) ?? 0) + 1;
    if (!Number.isSafeInteger(count)) {
      throw new RangeError("Trigger count is outside the safe integer range");
    }
    counters.set(key, count);
    return { count };
  },
  scheduleChat = (
    session: Session,
    matches: (entry: ChatTrigger) => boolean,
    log: GameLogEvent,
  ): Pick<Session, "contentFailures" | "counters" | "pending" | "suppression"> => {
    const suppression = new Map(session.suppression),
      counters = new Map(session.counters),
      contentFailures = [...session.contentFailures],
      pending: Session["pending"] = [],
      accept = (trigger: ChatTrigger, key: string, values: Session["alerts"][number]["values"]) => {
        const alert = scheduleAlert(trigger, session.elapsedMs);
        if (trigger.suppressMs !== undefined) {
          suppression.set(key, session.elapsedMs);
        }
        if (trigger.counterKey !== undefined) {
          alert.values = countMatch(counters, trigger.counterKey);
        } else if (values !== undefined) {
          alert.values = values;
        }
        pending.push(alert);
      };
    for (const trigger of session.encounter.chatTriggers.filter(matches)) {
      const key = trigger.suppressionKey ?? trigger.messageKey,
        previous = suppression.get(key);
      if (
        trigger.suppressMs === undefined ||
        previous === undefined ||
        session.elapsedMs - previous >= trigger.suppressMs
      ) {
        const resolved = resolveChat(trigger, session, log);
        if (typeof resolved === "string") {
          contentFailures.push(
            Object.freeze({
              hook: "chatResolve",
              messageKey: trigger.messageKey,
              reason: resolved,
            }),
          );
        } else if (resolved !== undefined) {
          // A failed or declined match leaves suppression available to the next rule.
          accept(trigger, key, resolved.values);
        }
      }
    }
    return { contentFailures, counters, pending, suppression };
  };

export { scheduleChat };
