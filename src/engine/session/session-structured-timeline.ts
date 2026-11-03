import { timelineInput } from "$src/engine/timeline/timeline-input";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { compact } from "es-toolkit/array";

import type { prepare } from "./session-input";
import { sessionState } from "./session-state";

type Session = ReturnType<typeof sessionState.create>;
type PreparedInput = ReturnType<typeof prepare>;
type Frame = ReturnType<typeof timelineRuntime.step>;

const observations = (current: Session, event: PreparedInput) => {
    if (current.zoneId !== current.encounter.zoneId) {
      return [];
    }
    if (event.kind === "log" && event.parsed.kind === "event") {
      return compact([timelineInput.observation(event.parsed.event)]);
    }
    // Wrapped LogLine messages already take the numbered log path.
    if (event.kind === "overlayEvent") {
      return compact([timelineInput.message(event.message)]);
    }
    return [];
  },
  advanceFrame = (
    current: Session,
    event: PreparedInput,
    previous: { frame: Frame; zoneId: string | undefined },
  ) => {
    const atMs = current.elapsedMs;
    if (
      event.kind === "reset" ||
      event.kind === "sourceLost" ||
      current.zoneId !== previous.zoneId ||
      current.playerInvalidated
    ) {
      return timelineRuntime.step(previous.frame, { atMs, kind: "reset" });
    }
    return timelineRuntime.step(previous.frame, {
      atMs,
      kind: "advance",
      signals: observations(current, event),
    });
  },
  bindCue = (current: Session, cue: Frame["cues"][number]) => {
    if (cue.bindingId === undefined) {
      return undefined;
    }
    const trigger = current.encounter.timelineTriggers[Number(cue.bindingId)];
    if (trigger !== undefined) {
      const dueMs = cue.atMs + (trigger.delayMs ?? 0);
      if (!Number.isSafeInteger(dueMs)) {
        throw new RangeError("Structured alert time is outside the safe integer range");
      }
      return {
        ...sessionState.createAlert(dueMs, trigger.messageKey, trigger),
        timelineOwner: { occurrenceId: cue.occurrenceId, scopeId: cue.scopeId },
      };
    }
    throw new Error("Unknown structured timeline binding");
  },
  updatePending = (current: Session, frame: Frame) => {
    const closed = new Map(frame.cancelledScopes.map((owner) => [owner.id, owner.atMs])),
      active = new Set(frame.scopes.map((owner) => owner.id)),
      retain = (alert: Session["alerts"][number]) => {
        if (alert.timelineOwner === undefined) {
          return true;
        }
        if (frame.cleared) {
          return active.has(alert.timelineOwner.scopeId);
        }
        return alert.dueMs < (closed.get(alert.timelineOwner.scopeId) ?? Number.POSITIVE_INFINITY);
      },
      pending = current.pending.filter(retain);
    for (const cue of frame.cues) {
      const alert = bindCue(current, cue);
      if (alert !== undefined && retain(alert)) {
        pending.push(alert);
      }
    }
    return pending;
  },
  updateStructured = (current: Session, previous: Session, event: PreparedInput): Session => {
    const { structured } = previous;
    if (structured !== undefined) {
      const frame = advanceFrame(current, event, {
        frame: structured.frame,
        zoneId: previous.zoneId,
      });
      if (
        frame.diagnostics.some((item) => item.kind === "ambiguous" || item.kind === "violation")
      ) {
        throw new Error("Ambiguous or invalid structured timeline execution");
      }
      return {
        ...current,
        cleared: current.cleared || frame.cleared,
        pending: updatePending(current, frame),
        structured: { ...structured, frame },
      };
    }
    return current;
  };

export { updateStructured };
