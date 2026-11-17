import { timelineInput } from "$src/engine/timeline/timeline-input";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { world } from "$src/engine/world/world";
import { compact } from "es-toolkit/array";

import type { prepare } from "./session-input";
import { sessionSchemas as schemas } from "./session-schema";
import { sessionState } from "./session-state";
import { timelineAudience } from "./timeline-audience";

type Session = ReturnType<typeof sessionState.create>;
type PreparedInput = ReturnType<typeof prepare>;
type Frame = ReturnType<typeof timelineRuntime.step>;
type TimelineWait = NonNullable<Session["structured"]>["waits"][number];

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
    previous: { frame: Frame; zoneId: string | undefined; world: Session["world"] },
  ) => {
    const atMs = current.elapsedMs;
    if (
      event.kind === "reset" ||
      event.kind === "sourceLost" ||
      current.zoneId !== previous.zoneId ||
      current.playerInvalidated ||
      current.encounterReset !== undefined
    ) {
      return timelineRuntime.step(previous.frame, { atMs, kind: "reset" });
    }
    return timelineRuntime.step(previous.frame, {
      atMs,
      sequence: current.sequence,
      kind: "advance",
      signals: observations(current, event).map((signal) => {
        if (signal.kind !== "InCombat") {
          return signal;
        }
        const transition = world.combatTransition(
          previous.world.combat?.event.inGameCombat,
          signal.fields.inGameCombat === "1",
        );
        return {
          kind: signal.kind,
          fields: {
            ...signal.fields,
            // First snapshots and restored observations do not establish a transition.
            isGameEntering: String(Number(transition === "entered")),
            isGameLeaving: String(Number(transition === "left")),
          },
        };
      }),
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
    playerValues: { player: string } | undefined,
  ) => {
    const { alert, trigger } = binding;
    if (trigger.resolve === undefined) {
      return playerValues === undefined ? alert : { ...alert, values: playerValues };
    }
    try {
      const result = schemas.resolvedAlertSchema.safeParse(
        trigger.resolve(world.queries(playerFrame.world, atMs, playerFrame.positionSequenceFloor)),
      );
      if (
        !result.success ||
        result.data.messageKey !== trigger.messageKey ||
        result.data.instruction !== undefined
      ) {
        return "invalidResult";
      }
      const values = { ...result.data.values, ...playerValues };
      if (
        result.data.values === undefined ||
        trigger.resolveParameters?.some(
          (key) => key !== trigger.elapsedValueKey && !Object.hasOwn(values, key),
        ) === true
      ) {
        return "invalidResult";
      }
      return { ...alert, values };
    } catch {
      return "exception";
    }
  },
  advanceWaits = (
    waits: TimelineWait[],
    pending: Session["pending"],
    active: Set<string>,
    elapsedMs: number,
  ): TimelineWait[] => {
    const remaining: TimelineWait[] = [];
    for (const wait of waits) {
      const { alert, elapsedValueKey, startedMs, waitMs } = wait;
      if (!active.has(alert.timelineOwner.scopeId)) {
        continue;
      }
      // Measure from receipt of the first input that reaches the delayed start.
      if (startedMs === undefined && elapsedMs >= alert.dueMs) {
        remaining.push({ ...wait, startedMs: elapsedMs });
      } else if (startedMs !== undefined && elapsedMs - startedMs >= waitMs) {
        pending.push({
          ...alert,
          ...sessionState.createAlert(elapsedMs, alert.messageKey, alert, alert.instruction),
          values: { ...alert.values, [elapsedValueKey]: elapsedMs - startedMs },
        });
      } else {
        remaining.push(wait);
      }
    }
    return remaining;
  },
  resolveVisibleCue = (
    playerFrame: Session,
    binding: NonNullable<ReturnType<typeof bindCue>>,
    atMs: number,
    contentFailures: Session["contentFailures"],
  ) => {
    const playerValues = timelineAudience(playerFrame, binding.trigger.entryId);
    if (playerValues === false) {
      return undefined;
    }
    const result = resolveCue(playerFrame, binding, atMs, playerValues);
    if (typeof result === "string") {
      contentFailures.push({
        hook: "timelineResolve",
        messageKey: binding.alert.messageKey,
        reason: result,
      });
      return undefined;
    }
    return result;
  },
  canQueueCue = (
    { alert, trigger }: NonNullable<ReturnType<typeof bindCue>>,
    active: ReadonlySet<string>,
    cueLastAt: ReadonlyMap<string, number> | undefined,
    atMs: number,
  ) => {
    if (trigger.waitMs !== undefined && !active.has(alert.timelineOwner.scopeId)) {
      return false;
    }
    const { suppression } = trigger;
    if (suppression === undefined) {
      return true;
    }
    const lastAt = cueLastAt?.get(suppression.group);
    return lastAt === undefined || atMs - lastAt >= suppression.durationMs;
  },
  updatePending = (
    current: Session,
    previous: Session,
    frame: Frame,
    previousWaits: TimelineWait[],
    previousCueLastAt: ReadonlyMap<string, number> | undefined,
  ) => {
    const closed = new Map(frame.cancelledScopes.map((owner) => [owner.id, owner.atMs])),
      active = new Set(frame.scopes.map((owner) => owner.id)),
      retain = (alert: Session["alerts"][number]) => {
        if (alert.timelineOwner === undefined) {
          return true;
        }
        if (frame.timelineError !== undefined) {
          return false;
        }
        if (frame.cleared) {
          return active.has(alert.timelineOwner.scopeId);
        }
        return alert.dueMs < (closed.get(alert.timelineOwner.scopeId) ?? Number.POSITIVE_INFINITY);
      },
      pending = current.pending.filter(retain),
      contentFailures = [...current.contentFailures],
      waits = frame.timelineError === undefined ? [...previousWaits] : [],
      cueLastAt = frame.cleared ? undefined : previousCueLastAt;
    let updatedCueLastAt: Map<string, number> | undefined;
    for (const cue of frame.cues) {
      const binding = bindCue(current, cue);
      if (binding === undefined || !retain(binding.alert)) {
        continue;
      }
      if (!canQueueCue(binding, active, updatedCueLastAt ?? cueLastAt, cue.atMs)) {
        continue;
      }
      const { waitMs, elapsedValueKey, suppression } = binding.trigger;
      // Resolve only after ownership is checked so a cancelled cue cannot run content.
      // A sparse input can cross deadlines before its own observation becomes available.
      const playerFrame = cue.atMs < current.elapsedMs ? previous : current;
      const result = resolveVisibleCue(playerFrame, binding, cue.atMs, contentFailures);
      if (result === undefined) {
        continue;
      }
      if (suppression !== undefined) {
        updatedCueLastAt ??= new Map(cueLastAt);
        updatedCueLastAt.set(suppression.group, cue.atMs);
      }
      if (waitMs === undefined || elapsedValueKey === undefined) {
        pending.push(result);
      } else {
        waits.push({ alert: result, elapsedValueKey, waitMs });
      }
    }
    return {
      pending,
      contentFailures,
      cueLastAt: updatedCueLastAt ?? cueLastAt,
      waits: advanceWaits(waits, pending, active, current.elapsedMs),
    };
  },
  updateStructured = (current: Session, previous: Session, event: PreparedInput): Session => {
    const { structured } = previous;
    if (structured !== undefined) {
      const frame = advanceFrame(current, event, {
        frame: structured.frame,
        zoneId: previous.zoneId,
        world: previous.world,
      });
      // The first timeline start retains pre-pull observations; a restart closes the old pull.
      const scoped =
        frame.cleared && (!frame.running || structured.frame.running)
          ? { ...current, positionSequenceFloor: event.sequence }
          : current;
      const { waits, cueLastAt, ...delivery } = updatePending(
        scoped,
        previous,
        frame,
        structured.waits,
        structured.cueLastAt,
      );
      return {
        ...scoped,
        cleared: current.cleared || frame.cleared,
        ...delivery,
        structured: { ...structured, frame, waits, cueLastAt },
      };
    }
    return current;
  };

export { updateStructured };
