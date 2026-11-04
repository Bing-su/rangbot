import { jobRole } from "$src/engine/job-role";
import type { LogEvent } from "$src/engine/log/log-event";
import { overlayInput } from "$src/engine/overlay/overlay-input";
import { timeline } from "$src/engine/timeline/timeline";
import { world } from "$src/engine/world/world";
import { z } from "zod";

import { scheduleChat } from "./session-chat-triggers";
import { delivery } from "./session-delivery";
import { applyEncounterLogRules } from "./session-encounter-log-rules";
import { prepare } from "./session-input";
import { sessionSchemas as schemas } from "./session-schema";
import { sessionState } from "./session-state";
import { updateStructured } from "./session-structured-timeline";

type Session = ReturnType<typeof sessionState.create>;
type PreparedInput = ReturnType<typeof prepare>;
type PendingAlert = Session["pending"][number];
type CastEvent = Readonly<Extract<LogEvent, { kind: "StartsUsing" }>>;
type AbilityEvent = Extract<LogEvent, { kind: "Ability" | "NetworkAOEAbility" }>;
type HeadMarkerEvent = Extract<LogEvent, { kind: "headMarker" }>;
type GameLogEvent = Extract<LogEvent, { kind: "gameLog" }>;
type WorldQueries = ReturnType<typeof world.queries>;

const { create, createAlert, createContext } = sessionState,
  { checkPredicate, deliver, upcoming } = delivery,
  sequenceIncrement = 1,
  rearmTimeline = (session: Session, targetMs: number): string[] => {
    const rearmed = new Set(
      session.encounter.timelineTriggers.flatMap((trigger, triggerIndex) =>
        session.timeline.entries.flatMap((entry, entryIndex) => {
          if (entry.id === trigger.entryId && entry.offsetMs - trigger.beforeMs >= targetMs) {
            return [`${triggerIndex}:${entryIndex}`];
          }
          return [];
        }),
      ),
    );
    return session.timelineFired.filter((key) => !rearmed.has(key));
  },
  inSyncWindow = (difference: number, windowBeforeMs: number, windowAfterMs: number): boolean => {
    if (!Number.isSafeInteger(difference)) {
      throw new RangeError("Synchronization time is outside the safe integer range");
    }
    return difference <= windowBeforeMs && difference >= -windowAfterMs;
  },
  // Resolve windows before jumping so ambiguous evidence cannot silently choose a loop iteration.
  matchResync = (
    session: Session,
    abilityId: string,
    anchors: z.output<typeof schemas.resyncSchema>[],
  ): Session => {
    const origin = session.timeline.originMs;
    if (typeof origin === "undefined") {
      return session;
    }
    const [anchor, second] = anchors.filter(
      (candidate) =>
        candidate.abilityId === abilityId &&
        inSyncWindow(
          candidate.offsetMs - session.elapsedMs + origin,
          candidate.windowMs,
          candidate.windowAfterMs ?? candidate.windowMs,
        ),
    );
    if (typeof second !== "undefined") {
      throw new Error("Ambiguous timeline synchronization");
    }
    if (typeof anchor === "undefined") {
      return session;
    }
    const updated = Object.assign({}, session, {
      timeline: timeline.synchronize(
        session.timeline,
        anchor.targetMs ?? anchor.offsetMs,
        session.elapsedMs,
      ),
    });
    if (typeof anchor.targetMs !== "undefined") {
      updated.timelineFired = rearmTimeline(updated, anchor.targetMs);
    }
    return updated;
  },
  validateTriggerResult = (
    trigger: z.output<typeof schemas.triggerSchema>,
    result: unknown,
  ): z.output<typeof schemas.resolvedAlertSchema> | "invalidResult" => {
    if (typeof result === "undefined") {
      return { messageKey: trigger.messageKey };
    }
    const parsed = schemas.resolvedAlertSchema.safeParse(result);
    if (!parsed.success) {
      return "invalidResult";
    }
    const { messageKey } = parsed.data;
    if (messageKey !== trigger.messageKey && !trigger.messageKeys.includes(messageKey)) {
      return "invalidResult";
    }
    return parsed.data;
  },
  resolveTrigger = (
    trigger: z.output<typeof schemas.triggerSchema>,
    event: CastEvent,
    queries: WorldQueries,
  ): z.output<typeof schemas.resolvedAlertSchema> | "invalidResult" | "exception" => {
    if (typeof trigger.resolve === "undefined") {
      return { instruction: trigger.instruction, messageKey: trigger.messageKey };
    }
    try {
      const result = trigger.resolve(event, queries);
      return validateTriggerResult(trigger, result);
    } catch {
      return "exception";
    }
  },
  castAlert = (
    trigger: z.output<typeof schemas.triggerSchema>,
    event: CastEvent,
    dueMs: number,
    resolved: z.output<typeof schemas.resolvedAlertSchema>,
  ): PendingAlert => {
    const alert: PendingAlert = createAlert(
      dueMs,
      resolved.messageKey,
      trigger,
      resolved.instruction,
    );
    if (resolved.values !== undefined) {
      alert.values = resolved.values;
    }
    if (trigger.guard !== undefined) {
      alert.castGuard = Object.freeze({ event, test: trigger.guard });
    }
    return alert;
  },
  castDueTime = (elapsedMs: number, delayMs: number): number => {
    const dueMs = elapsedMs + delayMs;
    if (!Number.isSafeInteger(dueMs)) {
      throw new RangeError("Alert time is outside the safe integer range");
    }
    return dueMs;
  },
  queueCastTriggers = (session: Session, cast: CastEvent, abilityId: string): Session => {
    const immutableCast = Object.freeze(cast),
      queries = world.queries(session.world, session.elapsedMs),
      flags = new Set(session.flags),
      contentFailures = [...session.contentFailures],
      pending: PendingAlert[] = [];
    for (const trigger of session.encounter.triggers) {
      if (
        (trigger.abilityId !== undefined && trigger.abilityId !== abilityId) ||
        (trigger.requiresFlag !== undefined && !flags.has(trigger.requiresFlag))
      ) {
        // Nonmatching triggers leave the flag armed.
        continue;
      }
      if (trigger.condition !== undefined) {
        const result = checkPredicate(
          { event: immutableCast, test: trigger.condition },
          session.context,
          queries,
        );
        if (typeof result === "string") {
          contentFailures.push(
            Object.freeze({
              hook: "castCondition",
              messageKey: trigger.messageKey,
              reason: result,
            }),
          );
        }
        if (result !== true) {
          continue;
        }
      }
      const dueMs = castDueTime(session.elapsedMs, trigger.delayMs);
      // Resolve only after the delivery time has been validated.
      const resolved = resolveTrigger(trigger, immutableCast, queries);
      if (typeof resolved === "string") {
        contentFailures.push(
          Object.freeze({ hook: "castResolve", messageKey: trigger.messageKey, reason: resolved }),
        );
        continue;
      }
      pending.push(castAlert(trigger, immutableCast, dueMs, resolved));
      if (trigger.consumeFlag === true && trigger.requiresFlag !== undefined) {
        flags.delete(trigger.requiresFlag);
      }
    }
    // Construct the next session after all matching triggers have passed validation.
    return {
      ...session,
      contentFailures,
      flags,
      pending: [...session.pending, ...pending],
    };
  },
  applyCast = (session: Session, cast: CastEvent): Session => {
    const abilityId = cast.abilityId.toUpperCase(),
      updated = queueCastTriggers(session, cast, abilityId);
    if (
      session.timeline.originMs === undefined &&
      session.encounter.syncAbilityId !== undefined &&
      abilityId === session.encounter.syncAbilityId
    ) {
      return {
        ...updated,
        timeline: timeline.synchronize(
          session.timeline,
          session.encounter.syncOffsetMs,
          session.elapsedMs,
        ),
      };
    }
    return matchResync(updated, abilityId, session.encounter.resyncs);
  },
  applyAbility = (session: Session, ability: AbilityEvent): Session => {
    // Only the first target represents the shared action for synchronization.
    if (ability.targetIndex !== 0) {
      return session;
    }
    if (
      session.encounter.abilityCondition !== undefined &&
      !z
        .boolean()
        .parse(session.encounter.abilityCondition(Object.freeze(ability), session.context))
    ) {
      return session;
    }
    const abilityId = ability.abilityId.toUpperCase();
    if (
      session.timeline.originMs === undefined &&
      abilityId === session.encounter.syncAbilityExecutionId
    ) {
      return {
        ...session,
        timeline: timeline.synchronize(
          session.timeline,
          session.encounter.syncOffsetMs,
          session.elapsedMs,
        ),
      };
    }
    return matchResync(session, abilityId, session.encounter.abilityResyncs);
  },
  applyHeadMarker = (session: Session, marker: HeadMarkerEvent): Session => {
    const pending = session.encounter.headMarkers
      .filter(
        (trigger) =>
          trigger.markerId === marker.markerId.toUpperCase() &&
          (trigger.target === "any" ||
            (session.playerId !== undefined && marker.targetId.toUpperCase() === session.playerId)),
      )
      // Validate delivery before choosing identity-specific wording.
      .map((trigger) => {
        const dueMs = session.elapsedMs + trigger.delayMs;
        if (!Number.isSafeInteger(dueMs)) {
          throw new RangeError("Alert time is outside the safe integer range");
        }
        // Select self wording only with known identity, e.g. a stack marker on the local actor ID.
        const self =
            session.playerId !== undefined && marker.targetId.toUpperCase() === session.playerId,
          cue = { ...trigger };
        if (self) {
          cue.messageKey = trigger.selfMessageKey ?? trigger.messageKey;
          cue.severity = trigger.selfSeverity ?? trigger.severity;
        }
        // Keep name values local to the alert; no game identity is persisted in catalogs.
        const alert = createAlert(dueMs, cue.messageKey, cue);
        if (trigger.target === "any") {
          alert.values = { target: marker.target || marker.targetId };
        }
        return alert;
      });
    return { ...session, pending: [...session.pending, ...pending] };
  },
  matchesChat = (
    log: GameLogEvent,
    entry: {
      code: string;
      mode: "exact" | "prefix" | "suffix";
      text: string;
    },
  ): boolean => {
    if (entry.code !== log.code.toUpperCase()) {
      return false;
    }
    if (entry.mode === "suffix") {
      return log.text.endsWith(entry.text);
    }
    if (entry.mode === "prefix") {
      return log.text.startsWith(entry.text);
    }
    return entry.text === log.text;
  },
  chatControls = (
    session: Session,
    matches: (entry: Parameters<typeof matchesChat>[1]) => boolean,
  ) => {
    const origin = session.timeline.originMs,
      syncs = session.encounter.chatSync.filter((anchor) => {
        if (!matches(anchor)) {
          return false;
        }
        if (anchor.windowAfterMs === undefined || origin === undefined) {
          return true;
        }
        // The opening emote only re-synchronizes at or just after zero.
        return inSyncWindow(anchor.offsetMs - session.elapsedMs + origin, 0, anchor.windowAfterMs);
      }),
      resets = session.encounter.chatResets.filter(matches),
      resyncs = session.encounter.chatResyncs.filter((anchor) => {
        if (!matches(anchor) || origin === undefined) {
          return false;
        }
        return inSyncWindow(
          anchor.offsetMs - session.elapsedMs + origin,
          anchor.windowMs,
          anchor.windowMs,
        );
      }),
      jumps = session.encounter.chatJumps.filter((anchor) => {
        if (!matches(anchor) || origin === undefined) {
          return false;
        }
        return inSyncWindow(
          anchor.offsetMs - session.elapsedMs + origin,
          anchor.windowBeforeMs,
          anchor.windowAfterMs,
        );
      });
    return { jumps, resets, resyncs, syncs };
  },
  updateWatch = (
    session: Session,
    watch: Session["encounter"]["proximityWatches"][number] | undefined,
  ): Session["proximityWatch"] => {
    let { proximityWatch } = session;
    if (watch !== undefined && session.sequence !== undefined) {
      const expiresMs = session.elapsedMs + watch.timeoutMs,
        watchId = session.sequence + sequenceIncrement;
      if (!Number.isSafeInteger(expiresMs) || !Number.isSafeInteger(watchId)) {
        throw new RangeError("Proximity watch expiration is outside the safe integer range");
      }
      // The chosen log language determines the game-world target name.
      let targetName = watch.targetNames.en;
      if (session.context.logLanguage === "ko") {
        targetName = watch.targetNames.ko;
      }
      proximityWatch = {
        distance: watch.distance,
        expiresMs,
        messageKey: watch.messageKey,
        startedMs: session.elapsedMs,
        targetName,
        watchId,
      };
    }
    return proximityWatch;
  },
  // Reset flat encounter execution while callers decide which observations to retain.
  resetFlatEncounter = (session: Session): Session => ({
    ...session,
    cleared: true,
    counters: new Map(),
    deferred: [],
    flags: new Set(),
    logRuleState: new Map(),
    logRuleTasks: [],
    outputOwners: new Map(),
    positionRequests: [],
    fight: Object.freeze({}),
    mechanicOwner: undefined,
    pending: [],
    proximityWatch: undefined,
    suppression: new Map(),
    timeline: timeline.reset(session.timeline),
    timelineFired: [],
  }),
  // One chat event can select one anchor, while independently scheduling chat triggers.
  applyGameLog = (session: Session, log: GameLogEvent): Session => {
    const matches = (entry: Parameters<typeof matchesChat>[1]): boolean => matchesChat(log, entry),
      { jumps, resets, resyncs, syncs } = chatControls(session, matches),
      scheduled = scheduleChat(session, matches, log),
      matchingWatches = session.encounter.proximityWatches.filter(matches);
    let nextTimeline = session.timeline,
      { timelineFired } = session;
    if (
      syncs.length + resets.length + resyncs.length + jumps.length > 1 ||
      matchingWatches.length > 1
    ) {
      throw new Error("Ambiguous game log synchronization");
    }
    const [sync] = syncs,
      [reset] = resets,
      [resync] = resyncs,
      [jump] = jumps;
    if (sync !== undefined) {
      nextTimeline = timeline.synchronize(session.timeline, sync.offsetMs, session.elapsedMs);
    }
    if (resync !== undefined) {
      nextTimeline = timeline.synchronize(session.timeline, resync.offsetMs, session.elapsedMs);
    }
    if (jump !== undefined) {
      nextTimeline = timeline.synchronize(session.timeline, jump.targetMs, session.elapsedMs);
      timelineFired = rearmTimeline(session, jump.targetMs);
    }
    if (reset !== undefined) {
      return {
        ...resetFlatEncounter(session),
        contentFailures: scheduled.contentFailures,
      };
    }
    const proximityWatch = updateWatch(session, matchingWatches[0]);
    return {
      ...session,
      contentFailures: scheduled.contentFailures,
      counters: scheduled.counters,
      flags: new Set([
        ...session.flags,
        ...session.encounter.chatActions.filter(matches).map((action) => action.setFlag),
      ]),
      pending: [...session.pending, ...scheduled.pending],
      proximityWatch,
      suppression: scheduled.suppression,
      timeline: nextTimeline,
      timelineFired,
    };
  },
  updateZone = (session: Session, value: string): Session => {
    const zoneId = schemas.zoneIdentifier.parse(value);
    if (zoneId === session.zoneId) {
      return session;
    }
    return {
      ...resetFlatEncounter(session),
      job: undefined,
      playerId: undefined,
      playerName: undefined,
      role: undefined,
      world: world.empty,
      zoneChanged: true,
      zoneId,
    };
  },
  // An explicit territory observation invalidates identity and watches even on same-territory reentry.
  enterZone = (session: Session, zoneId: string): Session => ({
    ...updateZone(session, zoneId),
    cleared: true,
    initialZonePending: false,
    job: undefined,
    playerId: undefined,
    playerName: undefined,
    proximityWatch: undefined,
    role: undefined,
    world: world.empty,
  }),
  // Both source representations share missing-player detection and cancellation without inventing a log timestamp.
  updatePlayer = (session: Session, id: string, name: string | undefined): Session => {
    const rawId = id.toUpperCase(),
      missingPlayer = /^0+$/.test(rawId) || /^0*E0000000$/.test(rawId);
    let playerId: string | undefined = rawId,
      playerName = name;
    if (playerName === "") {
      playerName = undefined;
    }
    if (missingPlayer) {
      playerId = undefined;
      playerName = undefined;
    }
    if (missingPlayer || (session.playerId !== undefined && session.playerId !== playerId)) {
      return {
        ...resetFlatEncounter(session),
        job: undefined,
        playerId,
        playerInvalidated: true,
        playerName,
        role: undefined,
        world: world.observePlayer(
          world.clearPlayer(session.world, "lostOrReplaced"),
          playerId,
          session,
        ),
      };
    }
    if (session.playerId !== playerId) {
      return {
        ...session,
        job: undefined,
        playerId,
        playerName,
        proximityWatch: undefined,
        role: undefined,
        world: world.observePlayer(
          world.clearPlayer(session.world, "established"),
          playerId,
          session,
        ),
      };
    }
    return { ...session, playerName };
  },
  applyCombatLog = (session: Session, event: LogEvent): Session => {
    if (event.kind === "gameLog") {
      return applyGameLog(session, event);
    }
    if (event.kind === "headMarker") {
      return applyHeadMarker(session, event);
    }
    if (event.kind === "StartsUsing") {
      return applyCast(session, event);
    }
    if (event.kind === "Ability" || event.kind === "NetworkAOEAbility") {
      return applyAbility(session, event);
    }
    return session;
  },
  // Each supported input kind has different session effects.
  applyLog = (session: Session, input: Extract<PreparedInput, { kind: "log" }>): Session => {
    const { parsed } = input;
    if (parsed.kind === "invalid") {
      throw new Error("Invalid supported ACT log line");
    }
    if (parsed.kind !== "event") {
      return session;
    }
    const { event } = parsed;
    if (event.kind === "zone") {
      return enterZone(session, event.zoneId);
    }
    if (event.kind === "player") {
      return updatePlayer(session, event.playerId, event.name);
    }
    if (event.kind === "playerStats") {
      return {
        ...session,
        job: event.job,
        role: jobRole(event.job),
        world: world.observeLocalJob(session.world, event.job, input),
      };
    }
    if (event.kind === "party" && session.zoneId !== undefined) {
      return { ...session, world: world.observePartyList(session.world, input, event.members) };
    }
    if (session.zoneId !== session.encounter.zoneId) {
      return session;
    }
    return applyCombatLog(session, event);
  },
  applyMessage = (session: Session, message: ReturnType<typeof overlayInput.read>): Session => {
    const current = { ...session, messages: Object.freeze(message === undefined ? [] : [message]) };
    if (message?.event.type === "ChangeZone") {
      return enterZone(current, message.event.zoneID.toString(16));
    }
    if (message?.event.type === "ChangePrimaryPlayer") {
      // Numeric callback IDs use the same eight-digit hexadecimal actor identity as numbered logs.
      return updatePlayer(
        current,
        message.event.charID.toString(16).padStart(8, "0"),
        message.event.charName ?? undefined,
      );
    }
    return current;
  },
  observeNumberedLog = (
    current: Session,
    event: Extract<PreparedInput, { kind: "log" }>,
  ): Session => {
    // Wrapped logs retain their transport envelope on the frame but share numbered observations.
    let observation = event.messages[0],
      observed = current.world;
    if (observation?.event.type === "LogLine") {
      observation = event.messages[1] ?? overlayInput.fromObservation(event.parsed);
    }
    observed = world.observe(observed, event, observation);
    if (event.parsed.kind === "event" && current.zoneId !== undefined) {
      observed = world.observeActor(observed, event.parsed.event, event);
    }
    if (event.parsed.kind === "event") {
      current.logEvent = event.parsed.event;
    }
    return applyLog(
      {
        ...current,
        messages: event.messages,
        record: event.record,
        world: observed,
      },
      event,
    );
  },
  applyProximity = (
    current: Session,
    event: Extract<PreparedInput, { kind: "proximity" }>,
  ): Session => {
    const watch = current.proximityWatch;
    if (
      watch === undefined ||
      watch.watchId !== event.watchId ||
      event.distance >= watch.distance
    ) {
      return current;
    }
    // Construct the alert only after matching the active watch.
    const alert = createAlert(current.elapsedMs, watch.messageKey, {
      severity: "info",
    });
    return { ...current, pending: [...current.pending, alert], proximityWatch: undefined };
  },
  removeUnavailableObservation = (current: Session, kind: PreparedInput["kind"]): Session => {
    if (kind === "combatStateUnavailable") {
      // Missing data invalidates the observation without simulating an InCombat transition.
      const { combat: _combat, ...remaining } = current.world;
      return { ...current, world: Object.freeze(remaining) };
    }
    if (kind === "jobGaugeUnavailable") {
      const { gauge: _gauge, ...remaining } = current.world;
      return { ...current, world: Object.freeze(remaining) };
    }
    if (kind === "partyRosterUnavailable") {
      // Numbered party membership is independent of the callback roster.
      const { party: _party, ...remaining } = current.world;
      return { ...current, world: Object.freeze(remaining) };
    }
    return current;
  },
  applyInput = (current: Session, event: PreparedInput): Session => {
    if (event.kind === "sourceLost") {
      return {
        ...resetFlatEncounter(current),
        initialZonePending: false,
        job: undefined,
        playerId: undefined,
        playerName: undefined,
        role: undefined,
        world: world.empty,
        zoneId: undefined,
      };
    }
    if (event.kind === "reset") {
      return resetFlatEncounter(current);
    }
    if (event.kind === "log") {
      return observeNumberedLog(current, event);
    }
    if (event.kind === "overlayEvent") {
      return applyMessage(
        { ...current, world: world.observe(current.world, event, event.message) },
        event.message,
      );
    }
    if (event.kind === "zoneSnapshot") {
      if (!current.initialZonePending) {
        return current;
      }
      return { ...updateZone(current, event.zoneId), initialZonePending: false };
    }
    if (event.kind === "proximity") {
      return applyProximity(current, event);
    }
    return removeUnavailableObservation(current, event.kind);
  },
  // Input kinds have distinct reset and delivery semantics.
  advance = (session: Session, event: PreparedInput): Session => {
    const current = {
      ...session,
      alerts: [],
      alertChanges: [],
      cleared: false,
      contentFailures: [],
      ruleTrace: [],
      elapsedMs: event.elapsedMs,
      inputKind: event.kind,
      logEvent: undefined as Readonly<LogEvent> | undefined,
      messages: Object.freeze([]),
      playerInvalidated: false,
      record: undefined,
      sequence: event.sequence,
      zoneChanged: false,
    };
    if (
      event.elapsedMs < session.elapsedMs ||
      (session.sequence !== undefined && event.sequence <= session.sequence)
    ) {
      throw new RangeError("Session input is out of order");
    }
    if (
      current.proximityWatch !== undefined &&
      event.elapsedMs > current.proximityWatch.expiresMs
    ) {
      current.proximityWatch = undefined;
    }
    return applyInput(current, event);
  },
  // Apply one received record atomically; ordered replay uses this identical source-clock boundary.
  step = (previous: Session, input: unknown): Session => {
    const event = prepare(input);
    const current = updateStructured(advance(previous, event), previous, event);
    return deliver(applyEncounterLogRules(current, previous, event), previous);
  },
  setContext = (session: Session, context: unknown) => ({
    ...session,
    context: createContext(context),
  }),
  session = { create, setContext, step, upcoming };

export { session };
