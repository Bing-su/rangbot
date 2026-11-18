import { timelineInput } from "$src/engine/timeline/timeline-input";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { world } from "$src/engine/world/world";

import type { prepare } from "./session-input";
import { sessionSchemas as schemas } from "./session-schema";
import { sessionState } from "./session-state";
import { timelineAudience } from "./timeline-audience";

type Session = ReturnType<typeof sessionState.create>;
type PreparedInput = ReturnType<typeof prepare>;
type Frame = ReturnType<typeof timelineRuntime.step>;
type TimelineWait = NonNullable<Session["structured"]>["waits"][number];
type RetainAlert = (alert: Session["pending"][number]) => boolean;

const observations = (current: Session, event: PreparedInput) => {
    if (current.zoneId !== current.encounter.zoneId || current.structured === undefined) {
      return [];
    }
    // Wrapped LogLine messages already take the numbered log path.
    let signal: ReturnType<typeof timelineInput.observation>;
    if (event.kind === "overlayEvent") {
      signal = timelineInput.message(event.message);
    } else if (event.kind === "log" && event.parsed.kind === "event") {
      signal = timelineInput.observation(event.parsed.event);
    }
    return signal !== undefined && current.structured.signalKinds.has(signal.kind) ? [signal] : [];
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
  checkCueCondition = (
    playerFrame: Session,
    { trigger, alert }: NonNullable<ReturnType<typeof bindCue>>,
    contentFailures: Session["contentFailures"],
  ): boolean => {
    if (trigger.condition === undefined) {
      return true;
    }
    let reason: "exception" | "invalidResult" = "invalidResult";
    try {
      const allowed = trigger.condition({ state: playerFrame.sharedState });
      if (typeof allowed === "boolean") {
        return allowed;
      }
    } catch {
      reason = "exception";
    }
    contentFailures.push({ hook: "timelineCondition", messageKey: alert.messageKey, reason });
    return false;
  },
  resolveVisibleCue = (
    playerFrame: Session,
    binding: NonNullable<ReturnType<typeof bindCue>>,
    atMs: number,
    contentFailures: Session["contentFailures"],
  ) => {
    const playerValues = timelineAudience(playerFrame, binding.trigger.entryId);
    if (playerValues === false || !checkCueCondition(playerFrame, binding, contentFailures)) {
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
  retainTimelineAlerts = (frame: Frame, active: ReadonlySet<string>): RetainAlert => {
    const closed = new Map(frame.cancelledScopes.map((owner) => [owner.id, owner.atMs])),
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
      };
    return retain;
  },
  prepareCues = (
    structured: NonNullable<Session["structured"]>,
    active: Set<string>,
    retain: RetainAlert,
  ) => {
    const { cues } = structured.frame;
    const first = cues.find(({ bindingId }) => bindingId !== undefined);
    if (first === undefined && structured.waits.length === 0) {
      return undefined;
    }
    const waits = [...structured.waits];
    let updatedCueLastAt: Map<string, number> | undefined;
    let next = 0;
    const through = (target: Session, atMs: number, snapshot = target) => {
      // The runtime emits cues chronologically, including deadlines crossed by sparse input.
      for (let cue = cues[next]; cue !== undefined && cue.atMs <= atMs; cue = cues[next]) {
        next += 1;
        const binding = bindCue(target, cue);
        if (
          binding === undefined ||
          !retain(binding.alert) ||
          !canQueueCue(binding, active, updatedCueLastAt ?? structured.cueLastAt, cue.atMs)
        ) {
          continue;
        }
        const result = resolveVisibleCue(snapshot, binding, cue.atMs, target.contentFailures);
        if (result === undefined) {
          continue;
        }
        const { waitMs, elapsedValueKey, suppression } = binding.trigger;
        if (suppression !== undefined) {
          updatedCueLastAt ??= new Map(structured.cueLastAt);
          updatedCueLastAt.set(suppression.group, cue.atMs);
        }
        if (waitMs === undefined || elapsedValueKey === undefined) {
          target.pending.push(result);
        } else {
          waits.push({ alert: result, elapsedValueKey, waitMs });
        }
      }
    };
    return {
      firstAtMs: first?.atMs ?? Number.POSITIVE_INFINITY,
      through,
      finish(target: Session) {
        through(target, target.elapsedMs);
        // Measured waits begin when the input reaches their delay, even during sparse replay.
        target.structured = {
          ...structured,
          waits: advanceWaits(waits, target.pending, active, target.elapsedMs),
          cueLastAt: updatedCueLastAt ?? structured.cueLastAt,
        };
      },
    };
  },
  updateStructured = (
    current: Session,
    previous: Session,
    event: PreparedInput,
  ): { session: Session; cues: TimelineCues } => {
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
      const active = new Set(frame.scopes.map(({ id }) => id));
      const retain = retainTimelineAlerts(frame, active);
      const next = {
        ...structured,
        frame,
        waits: frame.timelineError === undefined ? structured.waits : [],
        cueLastAt: frame.cleared ? undefined : structured.cueLastAt,
      };
      return {
        session: {
          ...scoped,
          cleared: current.cleared || frame.cleared,
          pending: current.pending.filter(retain),
          structured: next,
        },
        cues: prepareCues(next, active, retain),
      };
    }
    return { session: current, cues: undefined };
  };

export type TimelineCues = ReturnType<typeof prepareCues>;
export { updateStructured };
