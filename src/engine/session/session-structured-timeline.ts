import { timelineInput } from "$src/engine/timeline/timeline-input";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { world } from "$src/engine/world/world";
import { compact } from "es-toolkit/array";

import type { prepare } from "./session-input";
import { sessionSchemas as schemas } from "./session-schema";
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
    if (trigger === undefined) {
      throw new Error("Unknown structured timeline binding");
    }
    const dueMs = cue.atMs + (trigger.delayMs ?? 0);
    if (!Number.isSafeInteger(dueMs)) {
      throw new RangeError("Structured alert time is outside the safe integer range");
    }
    const alert = {
      ...sessionState.createAlert(dueMs, trigger.messageKey, trigger),
      ...(trigger.outputId === undefined ? {} : { outputId: trigger.outputId }),
      authorOrder:
        trigger.order === undefined || current.sequence === undefined
          ? undefined
          : { sequence: current.sequence, order: trigger.order },
      timelineOwner: { occurrenceId: cue.occurrenceId, scopeId: cue.scopeId },
    };
    return { alert, trigger };
  },
  resolveCue = (
    playerFrame: Session,
    binding: NonNullable<ReturnType<typeof bindCue>>,
    atMs: number,
  ) => {
    const { alert, trigger } = binding;
    if (trigger.resolve === undefined) {
      return alert;
    }
    try {
      const result = schemas.resolvedAlertSchema.safeParse(
        trigger.resolve(world.queries(playerFrame.world, atMs)),
      );
      if (
        !result.success ||
        result.data.messageKey !== trigger.messageKey ||
        result.data.instruction !== undefined
      ) {
        return "invalidResult";
      }
      const { values } = result.data;
      if (
        values === undefined ||
        trigger.resolveParameters?.some((key) => !Object.hasOwn(values, key)) === true
      ) {
        return "invalidResult";
      }
      return { ...alert, values };
    } catch {
      return "exception";
    }
  },
  updatePending = (current: Session, previous: Session, frame: Frame) => {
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
      pending = current.pending.filter(retain),
      contentFailures = [...current.contentFailures];
    for (const cue of frame.cues) {
      const binding = bindCue(current, cue);
      if (binding === undefined || !retain(binding.alert)) {
        continue;
      }
      // Resolve only after ownership is checked so a cancelled cue cannot run content.
      // A sparse input can cross deadlines before its own observation becomes available.
      const playerFrame = cue.atMs < current.elapsedMs ? previous : current,
        result = resolveCue(playerFrame, binding, cue.atMs);
      if (typeof result === "string") {
        contentFailures.push({
          hook: "timelineResolve",
          messageKey: binding.alert.messageKey,
          reason: result,
        });
      } else {
        pending.push(result);
      }
    }
    return { pending, contentFailures };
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
        ...updatePending(current, previous, frame),
        structured: { ...structured, frame },
      };
    }
    return current;
  };

export { updateStructured };
