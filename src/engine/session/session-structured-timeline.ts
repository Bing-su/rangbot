import { timelineInput } from "$src/engine/timeline/timeline-input";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { world } from "$src/engine/world/world";

import type { prepare } from "./session-input";
import { resetsEncounter } from "./session-lifecycle";
import { sessionSchemas as schemas } from "./session-schema";
import { sessionState } from "./session-state";

type Session = ReturnType<typeof sessionState.create>;
type PreparedInput = ReturnType<typeof prepare>;
type Frame = ReturnType<typeof timelineRuntime.step>;
type StructuredState = NonNullable<Session["structured"]>;
type TimelineWait = StructuredState["waits"][number];
type RetainAlert = (alert: Session["pending"][number]) => boolean;

type StructuredUpdate = { session: Session; cues: TimelineCues };

const observation = (current: Session, event: PreparedInput) => {
    if (current.zoneId !== current.encounter.zoneId) {
      return undefined;
    }
    // Wrapped LogLine messages already take the numbered log path.
    if (event.kind === "overlayEvent") {
      return timelineInput.message(event.message);
    }
    if (event.kind === "log" && event.parsed.kind === "event") {
      return timelineInput.observation(event.parsed.event);
    }
    return undefined;
  },
  advanceFrame = (
    current: Session,
    event: PreparedInput,
    previous: Session,
    structured: StructuredState,
  ) => {
    const atMs = current.elapsedMs;
    if (
      resetsEncounter(current.sourceChange) ||
      current.zoneId !== previous.zoneId ||
      current.encounterReset === "ended" ||
      current.encounterReset === "replaced"
    ) {
      return timelineRuntime.step(structured.frame, { atMs, kind: "reset" });
    }
    const signal = observation(current, event);
    const signals = [];
    if (signal !== undefined && structured.signalKinds.has(signal.kind)) {
      if (signal.kind === "InCombat") {
        const transition = world.combatTransition(current.world, current.sequence);
        // First snapshots and restored observations do not establish a transition.
        signals.push(timelineInput.withCombatTransition(signal, transition));
      } else if (
        signal.kind !== "Ability" ||
        current.actionObservation?.skipTimelineAbility !== true
      ) {
        signals.push(signal);
      }
    }
    return timelineRuntime.step(
      structured.frame,
      { atMs, sequence: current.sequence, kind: "advance", signals },
      { resetBeforeSignals: current.encounterReset === "combat-entered" },
    );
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
    const alert: Session["pending"][number] & {
      timelineOwner: { occurrenceId: string; scopeId: string };
    } = {
      ...sessionState.createAlert(dueMs, trigger.messageKey, trigger),
      authorOrder:
        trigger.order === undefined || current.sequence === undefined
          ? undefined
          : { sequence: current.sequence, order: trigger.order },
      timelineOwner: { occurrenceId: cue.occurrenceId, scopeId: cue.scopeId },
    };
    if (trigger.outputId !== undefined) {
      alert.outputId = trigger.outputId;
    }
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
        trigger.resolve(
          world.queries(playerFrame.world, atMs, playerFrame.positionSequenceFloor),
          playerFrame.sharedState,
        ),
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
      const result = schemas.conditionResult.safeParse(allowed);
      if (result.success) {
        return result.data;
      }
    } catch {
      reason = "exception";
    }
    contentFailures.push({ hook: "timelineCondition", messageKey: alert.messageKey, reason });
    return false;
  },
  resolveEligibleCue = (
    playerFrame: Session,
    binding: NonNullable<ReturnType<typeof bindCue>>,
    atMs: number,
    contentFailures: Session["contentFailures"],
  ) => {
    if (!checkCueCondition(playerFrame, binding, contentFailures)) {
      return undefined;
    }
    const result = resolveCue(playerFrame, binding, atMs);
    if (result === "invalidResult" || result === "exception") {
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
        const result = resolveEligibleCue(snapshot, binding, cue.atMs, target.contentFailures);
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
  ): StructuredUpdate => {
    const { structured } = previous;
    if (structured !== undefined) {
      const frame = advanceFrame(current, event, previous, structured);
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
