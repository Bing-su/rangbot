import type { LogEvent } from "$src/engine/log/log-event";
import { overlayInput } from "$src/engine/overlay/overlay-input";
import { world } from "$src/engine/world/world";

import { delivery } from "./session-delivery";
import { applyEncounterLogRules } from "./session-encounter-log-rules";
import { prepare } from "./session-input";
import { updateLifecycle } from "./session-lifecycle";
import { sessionSchemas as schemas } from "./session-schema";
import { sessionState } from "./session-state";
import { updateStructured } from "./session-structured-timeline";

type Session = ReturnType<typeof sessionState.create>;
type PreparedInput = ReturnType<typeof prepare>;
type GameLogEvent = Extract<LogEvent, { kind: "gameLog" }>;

const { create, createAlert, createContext } = sessionState,
  { deliver, upcoming, display } = delivery,
  sequenceIncrement = 1,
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
  // Discard pending encounter work while callers decide which observations to retain.
  resetEncounter = (session: Session): Session => ({
    ...session,
    cleared: true,
    logRuleState: new Map(),
    logRuleTasks: [],
    outputOwners: new Map(),
    positionRequests: [],
    sharedState: Object.freeze({}),
    mechanicOwner: undefined,
    rootActorId: undefined,
    defeatedActorId: undefined,
    pending: [],
    proximityWatch: undefined,
  }),
  armProximityWatch = (session: Session, log: GameLogEvent): Session => {
    const [watch, another] = session.encounter.proximityWatches.filter((entry) =>
      matchesChat(log, entry),
    );
    if (another !== undefined) {
      throw new Error("Ambiguous proximity watch");
    }
    return watch === undefined
      ? session
      : { ...session, proximityWatch: updateWatch(session, watch) };
  },
  updateZone = (session: Session, value: string): Session => {
    const zoneId = schemas.zoneIdentifier.parse(value);
    if (zoneId === session.zoneId) {
      return session;
    }
    return {
      ...resetEncounter(session),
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
    const rawId = id.toUpperCase().padStart(8, "0"),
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
        ...resetEncounter(session),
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
        world: world.observeLocalJob(session.world, event.job, input, "playerStats"),
      };
    }
    if (event.kind === "party" && session.zoneId !== undefined) {
      return { ...session, world: world.observePartyList(session.world, input, event) };
    }
    return event.kind === "gameLog" && session.zoneId === session.encounter.zoneId
      ? armProximityWatch(session, event)
      : session;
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
  removeUnavailableObservation = (current: Session, event: PreparedInput): Session => {
    const { kind } = event;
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
      // Numbered membership and newer scene observations survive a roster withdrawal.
      return {
        ...current,
        world: world.withdrawRoster(current.world, event, event.observationIssue),
      };
    }
    return current;
  },
  applyInput = (current: Session, event: PreparedInput): Session => {
    if (event.kind === "sourceLost") {
      return {
        ...resetEncounter(current),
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
      return resetEncounter(current);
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
    if (event.kind === "playerSnapshot") {
      const next = updatePlayer(current, event.playerId, event.playerName);
      return { ...next, world: world.observeLocalJob(next.world, event.job, event, "repository") };
    }
    if (event.kind === "proximity") {
      return applyProximity(current, event);
    }
    return removeUnavailableObservation(current, event);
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
      encounterReset: undefined,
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
    const next = applyInput(current, event),
      playerJob = world.queries(next.world, next.elapsedMs).player.job();
    return {
      ...next,
      job: playerJob.kind === "available" ? playerJob.observation.job : undefined,
      role: playerJob.kind === "available" ? playerJob.definition?.combatRole : undefined,
    };
  },
  // Apply one received record atomically; ordered replay uses this identical source-clock boundary.
  stepPrepared = (previous: Session, event: PreparedInput): Session => {
    const current = updateStructured(updateLifecycle(advance(previous, event)), previous, event);
    return deliver(applyEncounterLogRules(current, previous, event));
  },
  step = (previous: Session, input: unknown): Session => stepPrepared(previous, prepare(input)),
  // The router observes each source record once; definitions retain their own effects and old-frame world.
  stepObserved = (previous: Session, observation: Session, event: PreparedInput): Session => {
    const invalidated =
        observation.zoneChanged ||
        observation.playerInvalidated ||
        event.kind === "reset" ||
        event.kind === "sourceLost",
      base = invalidated ? resetEncounter(previous) : previous;
    let current: Session = {
      ...base,
      elapsedMs: observation.elapsedMs,
      sequence: observation.sequence,
      inputKind: observation.inputKind,
      zoneId: observation.zoneId,
      zoneChanged: observation.zoneChanged,
      initialZonePending: observation.initialZonePending,
      world: observation.world,
      job: observation.job,
      playerId: observation.playerId,
      playerName: observation.playerName,
      playerInvalidated: observation.playerInvalidated,
      role: observation.role,
      record: observation.record,
      messages: observation.messages,
      logEvent: observation.logEvent,
      cleared: observation.cleared,
      encounterReset: undefined,
      alerts: [],
      alertChanges: [],
      contentFailures: [],
      ruleTrace: [],
      positionRequests: [],
    };
    if (
      current.proximityWatch !== undefined &&
      current.elapsedMs > current.proximityWatch.expiresMs
    ) {
      current = { ...current, proximityWatch: undefined };
    }
    if (event.kind === "proximity") {
      current = applyProximity(current, event);
    }
    if (current.logEvent?.kind === "gameLog") {
      current = armProximityWatch(current, current.logEvent);
    }
    const next = updateStructured(updateLifecycle(current), previous, event);
    return deliver(applyEncounterLogRules(next, previous, event));
  },
  setContext = (session: Session, context: unknown) => ({
    ...session,
    context: createContext(context),
  }),
  session = { create, setContext, step, stepPrepared, stepObserved, upcoming, display };

export { session };
