import { normalizeActorId } from "$src/engine/actor-id";
import {
  actionExecutionIdentity,
  firstExecution,
  isActionEffect,
} from "$src/engine/log/action-execution";
import { overlayInput } from "$src/engine/overlay/overlay-input";
import { timelineInput } from "$src/engine/timeline/timeline-input";
import { world } from "$src/engine/world/world";

import { mechanicRounds } from "./mechanic-rounds";
import { delivery } from "./session-delivery";
import { applyEncounterLogRules } from "./session-encounter-log-rules";
import { prepare } from "./session-input";
import { resetsEncounter, updateLifecycle } from "./session-lifecycle";
import { type SessionContextInput, sessionSchemas as schemas } from "./session-schema";
import { sessionState } from "./session-state";
import { updateStructured } from "./session-structured-timeline";

type Session = ReturnType<typeof sessionState.create>;
type PreparedInput = ReturnType<typeof prepare>;
const { create, createContexts } = sessionState,
  { deliver, upcoming, display } = delivery,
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
    rounds: mechanicRounds.clear(session.rounds),
    rootActorId: undefined,
    defeatedActorId: undefined,
    pending: [],
  }),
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
      sourceChange: "territory-changed",
      zoneId,
    };
  },
  enterZone = (session: Session, zoneId: string): Session => {
    const current = updateZone(session, zoneId);
    return {
      ...current,
      cleared: true,
      initialZonePending: false,
      job: undefined,
      playerId: undefined,
      playerName: undefined,
      role: undefined,
      sourceChange: current.sourceChange ?? "territory-notice",
      world: world.empty,
    };
  },
  // Both source representations share missing-player detection and cancellation without inventing a log timestamp.
  updatePlayer = (session: Session, id: string, name: string | undefined): Session => {
    const playerId = normalizeActorId(id),
      playerName = playerId === undefined || name === "" ? undefined : name;
    if (
      playerId === undefined ||
      (session.playerId !== undefined && session.playerId !== playerId)
    ) {
      return {
        ...resetEncounter(session),
        job: undefined,
        playerId,
        playerName,
        role: undefined,
        sourceChange: "player-invalidated",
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
    return session;
  },
  applyMessage = (session: Session, message: ReturnType<typeof overlayInput.read>): Session => {
    const current = { ...session, messages: Object.freeze(message === undefined ? [] : [message]) };
    if (message?.event.type === "ChangeZone") {
      return enterZone(current, message.event.zoneID.toString(16));
    }
    if (message?.event.type === "ChangePrimaryPlayer") {
      return updatePlayer(
        current,
        message.event.charID.toString(16),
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
        sourceChange: "source-lost",
        world: world.empty,
        zoneId: undefined,
      };
    }
    if (event.kind === "reset") {
      return { ...resetEncounter(current), sourceChange: "reset" };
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
    return removeUnavailableObservation(current, event);
  },
  // Input kinds have distinct reset and delivery semantics.
  advance = (session: Session, event: PreparedInput): Session => {
    const current: Session = {
      ...session,
      alerts: [],
      alertChanges: [],
      cleared: false,
      contentFailures: [],
      ruleTrace: [],
      elapsedMs: event.elapsedMs,
      inputKind: event.kind,
      logEvent: undefined,
      messages: Object.freeze([]),
      encounterReset: undefined,
      record: undefined,
      sequence: event.sequence,
      sourceChange: undefined,
    };
    if (
      event.elapsedMs < session.elapsedMs ||
      (session.sequence !== undefined && event.sequence <= session.sequence)
    ) {
      throw new RangeError("Session input is out of order");
    }
    const next = applyInput(current, event),
      playerJob = world.queries(next.world, next.elapsedMs).player.job();
    return {
      ...next,
      job: playerJob.kind === "available" ? playerJob.observation.job : undefined,
      role: playerJob.kind === "available" ? playerJob.definition?.combatRole : undefined,
    };
  },
  observeExecution = (current: Session): Session => {
    const { logEvent, structured, executionAbilityIds } = current;
    // Territory notices can reuse the previous instance's caster and action sequence.
    const history = current.sourceChange === undefined ? current.actionExecutions : new Map();
    if (current.zoneId === current.encounter.zoneId && isActionEffect(logEvent)) {
      const identity = actionExecutionIdentity(logEvent);
      const [source, ability] = identity;
      const timelineTracks =
        structured?.signalKinds.has("Ability") === true &&
        timelineInput.tracksAbilityExecution(structured.abilityExecutionFilter, source, ability);
      if (timelineTracks || executionAbilityIds === undefined || executionAbilityIds.has(ability)) {
        const { history: nextHistory, execution } = firstExecution(history, logEvent, identity);
        if (execution !== undefined) {
          return { ...current, actionExecutions: nextHistory, actionObservation: { execution } };
        }
        const actionObservation = timelineTracks
          ? { skipTimelineAbility: true as const }
          : undefined;
        return { ...current, actionObservation };
      }
    }
    return { ...current, actionExecutions: history, actionObservation: undefined };
  },
  // Both input paths keep lifecycle, timeline, rules and delivery in this order.
  finishStep = (current: Session, previous: Session, event: PreparedInput): Session => {
    const lifecycle = updateLifecycle(observeExecution(current));
    const invalidated =
      current.sourceChange !== undefined || lifecycle.encounterReset !== undefined;
    const { session: next, cues } = updateStructured(
      invalidated ? { ...lifecycle, positionSequenceFloor: event.sequence } : lifecycle,
      previous,
      event,
    );
    return deliver(applyEncounterLogRules(next, previous, event, cues));
  },
  // Apply one received record atomically; ordered replay uses this identical source-clock boundary.
  stepPrepared = (previous: Session, event: PreparedInput): Session =>
    finishStep(advance(previous, event), previous, event),
  // oxlint-disable-next-line anti-slop/no-unknown-parameters -- Direct ingress goes through the same decoder as the adapter.
  step = (previous: Session, input: unknown): Session =>
    stepPrepared(previous, prepare(schemas.inputSchema.parse(input))),
  // The router observes each source record once; definitions retain their own effects and old-frame world.
  stepObserved = (previous: Session, observation: Session, event: PreparedInput): Session => {
    const base = resetsEncounter(observation.sourceChange) ? resetEncounter(previous) : previous;
    const current: Session = {
      ...base,
      elapsedMs: observation.elapsedMs,
      sequence: observation.sequence,
      inputKind: observation.inputKind,
      zoneId: observation.zoneId,
      sourceChange: observation.sourceChange,
      initialZonePending: observation.initialZonePending,
      world: observation.world,
      job: observation.job,
      playerId: observation.playerId,
      playerName: observation.playerName,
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
    return finishStep(current, previous, event);
  },
  setContext = (session: Session, context: SessionContextInput) => ({
    ...session,
    ...createContexts(context, session.encounter),
  }),
  session = { create, setContext, step, stepPrepared, stepObserved, upcoming, display };

export { session };
