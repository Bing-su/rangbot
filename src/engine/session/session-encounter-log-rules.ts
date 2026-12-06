import { type PositionOutcome, validatePositionResult } from "$src/engine/input/position-query";
import { contentEvent } from "$src/engine/log/log-field";
import { world } from "$src/engine/world/world";
import { freeze } from "immer";

import { encounterLogRule } from "./encounter-log-rule";
import { mechanicRounds } from "./mechanic-rounds";
import { ruleOutputs } from "./rule-outputs";
import { ruleScheduling } from "./rule-scheduling";
import type { prepare } from "./session-input";
import { sessionSchemas as schemas } from "./session-schema";
import { sessionState } from "./session-state";
import type { TimelineCues } from "./session-structured-timeline";

type Session = ReturnType<typeof sessionState.create>;
type Task = Session["logRuleTasks"][number];
type Rule = Task["rule"];
type Observations = Omit<Parameters<NonNullable<Rule["condition"]>>[0], "localState" | "state">;
type RuleState = NonNullable<ReturnType<Session["logRuleState"]["get"]>>;

const { maximumOwnedEntries, outputKey, upsert, retract, retractClosedOutputs, deliverKeyedCues } =
    ruleOutputs,
  { prepareSchedule, suppressionDeadline, requestPositions, continueWatch } = ruleScheduling,
  keySchema = schemas.valuesSchema.keyType,
  emptyState = Object.freeze({}),
  // Keep only per-frame metadata, with no actor data, captured values or log text.
  trace = (
    target: Session,
    task: Task,
    stage: Session["ruleTrace"][number]["stage"],
    reason: string,
    atMs = target.elapsedMs,
  ) => {
    if (target.ruleTrace.length < maximumOwnedEntries) {
      target.ruleTrace.push({
        ruleId: task.rule.id,
        ownerId: task.ownerId,
        sequence: task.sequence,
        invocation: task.invocation,
        atMs,
        stage,
        reason,
      });
    }
  },
  readState = (input: RuleState["localState"]) => {
    const result = schemas.valuesSchema.safeParse(input);
    return result.success ? Object.freeze(result.data) : undefined;
  },
  prepareContinuation = (
    rule: Rule,
    context: Parameters<NonNullable<Rule["updateState"]>>[0],
    target: Session,
  ) => {
    const next =
      rule.updateState === undefined
        ? { success: true as const, data: target.sharedState }
        : schemas.sharedStateSchema.safeParse(rule.updateState(context));
    if (!next.success) {
      return "invalidResult";
    }
    const sharedState = freeze(next.data, true),
      captured = Object.freeze({
        ...context,
        state: rule.scope === "territory" ? undefined : sharedState,
      }),
      capture =
        rule.capture === undefined
          ? { success: true as const, data: emptyState }
          : schemas.captureSchema.safeParse(rule.capture(captured));
    if (!capture.success) {
      return "invalidResult";
    }
    const snapshot = freeze(capture.data, true),
      schedule = prepareSchedule(
        rule,
        Object.freeze({ ...captured, capture: snapshot }),
        target.elapsedMs,
      );
    return schedule === "invalidResult"
      ? schedule
      : {
          ...schedule,
          localState: context.localState,
          capture: snapshot,
          sharedState,
        };
  },
  admit = (
    rule: Rule,
    observations: Observations,
    previous: RuleState | undefined,
    target: Session,
  ) => {
    const { elapsedMs, sharedState } = target;
    if (
      sharedState === undefined ||
      (previous !== undefined && elapsedMs < previous.suppressUntilMs)
    ) {
      return undefined;
    }
    const initial =
      previous?.localState ??
      (rule.initialLocalState === undefined ? emptyState : readState(rule.initialLocalState()));
    if (initial === undefined) {
      return "invalidResult";
    }
    const context = Object.freeze({
        ...observations,
        localState: initial,
        state: rule.scope === "territory" ? undefined : sharedState,
      }),
      common = rule.groupCondition === undefined ? true : rule.groupCondition(context),
      admitted = common && (rule.condition === undefined ? true : rule.condition(context));
    if (
      !schemas.conditionResult.safeParse(common).success ||
      !schemas.conditionResult.safeParse(admitted).success
    ) {
      return "invalidResult";
    }
    if (!admitted) {
      return undefined;
    }
    const suppressUntilMs = suppressionDeadline(rule, context, elapsedMs);
    if (suppressUntilMs === "invalidResult") {
      return suppressUntilMs;
    }
    const localState = rule.preRun === undefined ? initial : readState(rule.preRun(context));
    if (localState === undefined) {
      return "invalidResult";
    }
    const result = prepareContinuation(rule, Object.freeze({ ...context, localState }), target);
    return result === "invalidResult" ? result : { ...result, suppressUntilMs };
  },
  territoryOwner = (target: Session) =>
    target.zoneId === target.encounter.zoneId && target.sourceChange !== "player-invalidated"
      ? "territory"
      : undefined,
  owns = (target: Session, ownerId: string) =>
    target.mechanicOwner === ownerId ||
    territoryOwner(target) === ownerId ||
    target.structured?.frame.scopes.some(({ id }) => id === ownerId) === true,
  alertOrder = (task: Task, frame: Session) =>
    task.rule.order === undefined || frame.sequence === undefined
      ? undefined
      : { sequence: frame.sequence, order: task.rule.order },
  validOutputs = (
    snapshot: Session,
    task: Task,
    transition: ReturnType<typeof schemas.postRunSchema.parse>,
    outputId: string | undefined,
  ) => {
    const ids = new Set(outputId === undefined ? [] : [outputId]),
      messages = snapshot.encounter.messageContract;
    for (const alert of transition.alerts ?? []) {
      const keys =
        alert.speechKey === undefined ? [alert.messageKey] : [alert.messageKey, alert.speechKey];
      if (
        (alert.id !== undefined && ids.has(alert.id)) ||
        keys.some(
          (key) =>
            !Object.hasOwn(messages, key) ||
            messages[key]?.some((parameter) => !Object.hasOwn(alert.values ?? {}, parameter)) ===
              true,
        )
      ) {
        return false;
      }
      if (alert.id !== undefined) {
        ids.add(alert.id);
      }
    }
    if (transition.retract?.some((id) => ids.has(id)) === true) {
      return false;
    }
    const newIds = [...ids].filter((id) => !snapshot.outputOwners.has(outputKey(task.ownerId, id)));
    return newIds.length === 0 || snapshot.outputOwners.size + newIds.length <= maximumOwnedEntries;
  },
  parseTransition = (
    task: Task,
    snapshot: Session,
    result: ReturnType<NonNullable<Rule["postRun"]>>,
    outputId?: string,
  ) => {
    const transition = schemas.postRunSchema.safeParse(result === undefined ? {} : result);
    if (
      !transition.success ||
      (task.rule.scope === "territory" && transition.data.state !== undefined) ||
      (transition.data.state !== undefined && snapshot.encounter.initialState === undefined) ||
      !validOutputs(snapshot, task, transition.data, outputId)
    ) {
      return "invalidResult";
    }
    return transition.data;
  },
  prepareDecision = (
    task: Task,
    context: Parameters<NonNullable<Rule["guard"]>>[0],
    snapshot: Session,
  ) => {
    const { rule } = task,
      values = schemas.valuesSchema.safeParse(
        rule.resolve === undefined ? {} : rule.resolve(context),
      ),
      outputId = rule.outputId?.(context);
    if (
      !values.success ||
      (rule.outputId !== undefined && !keySchema.safeParse(outputId).success) ||
      rule.resolveParameters?.some((key) => !Object.hasOwn(values.data, key)) === true
    ) {
      return "invalidResult";
    }
    const result = rule.postRun?.(
        Object.freeze({
          ...context,
          outputId,
          values: rule.resolve === undefined ? undefined : Object.freeze(values.data),
        }),
      ),
      transition = parseTransition(task, snapshot, result, outputId);
    if (transition === "invalidResult") {
      return "invalidResult";
    }
    if (rule.alert !== undefined) {
      const alert: NonNullable<typeof transition.alerts>[number] = { ...rule.alert, id: outputId };
      if (rule.resolve !== undefined) {
        alert.values = values.data;
      }
      transition.alerts = [alert, ...(transition.alerts ?? [])];
    }
    return { transition };
  },
  resolve = (
    task: Task,
    localState: RuleState["localState"],
    snapshot: Session,
    elapsedMs: number,
    issuedSequence: number,
    query?: PositionOutcome,
  ) => {
    const { rule } = task;
    if (snapshot.sharedState === undefined) {
      return undefined;
    }
    const observations = {
        context: snapshot.triggerContext,
        event: task.event,
        nowMs: task.dueMs,
        capture: task.capture,
        localState,
        state: rule.scope === "territory" ? undefined : snapshot.sharedState,
        world: world.queries(snapshot.world, task.dueMs, snapshot.positionSequenceFloor),
      },
      context: Parameters<NonNullable<Rule["guard"]>>[0] = Object.freeze(
        query === undefined ? observations : { ...observations, query },
      ),
      relevant = rule.guard === undefined ? true : rule.guard(context);
    if (!schemas.conditionResult.safeParse(relevant).success) {
      return "invalidResult";
    }
    if (!relevant) {
      return undefined;
    }
    const continued =
      query === undefined
        ? requestPositions(task, context, elapsedMs, issuedSequence)
        : continueWatch(task, context, elapsedMs);
    if (continued !== undefined && continued !== "invalidResult" && "expiredAtMs" in continued) {
      const { expiredAtMs } = continued;
      const { query: _query, ...expiryContext } = context;
      const transition = parseTransition(
        task,
        snapshot,
        rule.watch?.onExpire?.(
          Object.freeze({
            ...expiryContext,
            nowMs: expiredAtMs,
            world: world.queries(snapshot.world, expiredAtMs, snapshot.positionSequenceFloor),
            lastQuery: query ?? task.watch?.lastQuery,
          }),
        ),
      );
      return transition === "invalidResult"
        ? transition
        : {
            transition,
            expiredAtMs,
          };
    }
    if (continued !== undefined) {
      return continued;
    }
    return prepareDecision(task, context, snapshot);
  },
  report = (session: Session, rule: Rule, reason: Session["contentFailures"][number]["reason"]) => {
    session.contentFailures.push({
      hook: "logRule",
      messageKey: rule.alert?.messageKey ?? rule.groupId ?? rule.id,
      reason,
    });
  },
  prepareDecisionAlerts = (
    target: Session,
    task: Task,
    alerts: NonNullable<ReturnType<typeof schemas.postRunSchema.parse>["alerts"]>,
  ) => {
    const authorOrder = alertOrder(task, target);
    return alerts.map(({ id, messageKey, instruction, values, expiresAtMs, ...options }) => {
      if (expiresAtMs !== undefined) {
        if (expiresAtMs <= target.elapsedMs) {
          return { id, alert: undefined };
        }
        options.durationMs = expiresAtMs - task.dueMs;
      }
      const alert = sessionState.createAlert(task.dueMs, messageKey, options, instruction);
      alert.scope = task.rule.scope;
      if (values !== undefined) {
        alert.values = values;
      }
      return { id, alert: authorOrder === undefined ? alert : { ...alert, authorOrder } };
    });
  },
  applyDecision = (
    target: Session,
    task: Task,
    decision: Exclude<ReturnType<typeof prepareDecision>, string>,
  ) => {
    const { transition } = decision,
      // Construct every output before committing retractions or task cancellation.
      alerts = prepareDecisionAlerts(target, task, transition.alerts ?? []),
      active = owns(target, task.ownerId);
    if (active) {
      for (const id of transition.retract ?? []) {
        retract(target, task.ownerId, id);
      }
      if (transition.cancelTasks !== undefined) {
        const keys = transition.cancelTasks === true ? undefined : new Set(transition.cancelTasks);
        target.logRuleTasks = target.logRuleTasks.filter((pending) => {
          if (
            pending.stateKey === task.stateKey &&
            (keys === undefined || (pending.taskKey !== undefined && keys.has(pending.taskKey)))
          ) {
            trace(target, pending, "cancel", "postRun", task.dueMs);
            return false;
          }
          return true;
        });
      }
    }
    for (const { id, alert } of alerts) {
      if (alert === undefined) {
        if (id !== undefined && active) {
          retract(target, task.ownerId, id);
        }
      } else if (id === undefined) {
        target.pending.push(alert);
      } else if (active) {
        upsert(target, task.ownerId, id, alert);
      }
    }
  },
  queueQueryTask = (target: Session, task: Task) => {
    if (!owns(target, task.ownerId)) {
      return true;
    }
    if (target.logRuleTasks.length >= maximumOwnedEntries) {
      report(target, task.rule, "invalidResult");
      return false;
    }
    target.logRuleTasks.push(task);
    if (task.query !== undefined) {
      trace(target, task, "query", "issued");
      target.positionRequests.push({
        ...task.query.request,
        requestId: task.query.id,
        issuedSequence: task.query.issuedSequence,
        expiresAtMs: task.dueMs,
      });
    }
    return true;
  },
  finish = (target: Session, task: Task, outcome: ReturnType<typeof resolve>) => {
    if (outcome === "invalidResult") {
      trace(target, task, "resolve", outcome, task.dueMs);
      report(target, task.rule, outcome);
      return false;
    }
    if (outcome === undefined) {
      trace(target, task, "resolve", "guard", task.dueMs);
      return true;
    }
    if ("retry" in outcome) {
      return queueQueryTask(target, outcome.retry);
    }
    if ("query" in outcome) {
      return queueQueryTask(target, outcome);
    }
    const completed = "expiredAtMs" in outcome ? { ...task, dueMs: outcome.expiredAtMs } : task;
    if ("expiredAtMs" in outcome) {
      trace(target, completed, "query", "watchExpired", completed.dueMs);
    }
    applyDecision(target, completed, outcome);
    trace(
      target,
      completed,
      "resolve",
      outcome.transition.diagnostic ?? "committed",
      completed.dueMs,
    );
    return true;
  },
  settle = (target: Session, snapshot: Session, task: Task, outcome?: PositionOutcome) => {
    const active = owns(target, task.ownerId),
      prior = (active ? target : snapshot).logRuleState.get(task.stateKey);
    if (prior?.ownerId !== task.ownerId) {
      return;
    }
    try {
      const query =
        task.query === undefined ? undefined : (outcome ?? { kind: "timeout" as const });
      if (query !== undefined) {
        trace(target, task, "query", query.kind, task.dueMs);
      }
      const resolved = resolve(
        task,
        prior.localState,
        active ? { ...snapshot, sharedState: target.sharedState } : snapshot,
        target.elapsedMs,
        target.sequence ?? task.sequence,
        query,
      );
      if (
        finish(target, task, resolved) &&
        active &&
        resolved !== undefined &&
        resolved !== "invalidResult" &&
        "transition" in resolved
      ) {
        const { localState, state: sharedState } = resolved.transition;
        if (localState !== undefined) {
          target.logRuleState.set(task.stateKey, {
            ...prior,
            localState: Object.freeze(localState),
          });
        }
        if (sharedState !== undefined) {
          target.sharedState = freeze(sharedState, true);
        }
      }
    } catch {
      trace(target, task, "resolve", "exception", task.dueMs);
      report(target, task.rule, "exception");
    }
  },
  cancel = (target: Session, event: Observations["event"], task: Task) => {
    const matcher = task.rule.task?.cancelOn;
    if (
      matcher === undefined ||
      !("on" in matcher) ||
      !encounterLogRule.matches(event, matcher.on)
    ) {
      return false;
    }
    try {
      const result = matcher.matches(
        Object.freeze({ event, original: task.event, capture: task.capture, key: task.taskKey }),
      );
      if (schemas.conditionResult.safeParse(result).success) {
        if (result) {
          trace(target, task, "cancel", "event");
        }
        return result;
      }
      report(target, task.rule, "invalidResult");
    } catch {
      report(target, task.rule, "exception");
    }
    return false;
  },
  commitTask = (
    target: Session,
    task: Task,
    localState: RuleState["localState"],
    sharedState: Session["sharedState"],
  ) => {
    const policy = task.rule.task?.policy;
    const tasks =
      policy === undefined && task.taskKey === undefined
        ? [...target.logRuleTasks]
        : target.logRuleTasks.filter(
            (other) =>
              other.stateKey !== task.stateKey ||
              other.taskKey !== task.taskKey ||
              (other.taskKey === undefined && other.rule.task?.policy === undefined),
          );
    if (policy === "keepPending" && tasks.length !== target.logRuleTasks.length) {
      return { localState, sharedState };
    }
    if (task.dueMs === target.elapsedMs) {
      const outcome = resolve(
          task,
          localState,
          { ...target, sharedState },
          target.elapsedMs,
          target.sequence ?? task.sequence,
        ),
        original = target.logRuleTasks;
      target.logRuleTasks = tasks;
      if (!finish(target, task, outcome)) {
        target.logRuleTasks = original;
        return undefined;
      }
      return outcome !== undefined && outcome !== "invalidResult" && "transition" in outcome
        ? {
            localState: Object.freeze(outcome.transition.localState ?? localState),
            sharedState: freeze(outcome.transition.state ?? sharedState ?? emptyState, true),
          }
        : { localState, sharedState };
    }
    if (tasks.length >= maximumOwnedEntries) {
      report(target, task.rule, "invalidResult");
      return undefined;
    }
    target.logRuleTasks = [...tasks, task];
    return { localState, sharedState };
  },
  commitRoundTask = (
    target: Session,
    task: Task,
    localState: RuleState["localState"],
    sharedState: Session["sharedState"],
  ) => {
    const group = task.roundGroup;
    if (task.rule.task?.oncePerRound !== true || group === undefined) {
      return commitTask(target, task, localState, sharedState);
    }
    const reservation = mechanicRounds.reserveTask(target.rounds, group, task);
    if (reservation.kind === "closed") {
      return undefined;
    }
    if (reservation.kind === "alreadyScheduled") {
      return { localState, sharedState };
    }
    const committed = commitTask(target, task, localState, sharedState);
    if (committed !== undefined) {
      target.rounds = reservation.rounds;
    }
    return committed;
  },
  acceptBoundaries = (target: Session, rule: Rule) => {
    const id = rule.groupId ?? rule.id;
    for (const task of mechanicRounds.accept(target, id)) {
      trace(target, task, "cancel", "roundClosed");
    }
    if (!target.cancellationTriggers.has(id)) {
      return;
    }
    target.logRuleTasks = target.logRuleTasks.filter((task) => {
      const cancellation = task.rule.task?.cancelOn;
      // Work admitted by this same input belongs to the new invocation.
      if (
        task.sequence === target.sequence ||
        cancellation === undefined ||
        !("triggerId" in cancellation)
      ) {
        return true;
      }
      if (cancellation.triggerId.includes(id)) {
        trace(target, task, "cancel", "trigger");
        return false;
      }
      return true;
    });
  },
  accept = (
    target: Session,
    rule: Rule,
    order: number,
    ownerId: string,
    roundGroup: string | undefined,
    observations: Observations,
  ) => {
    try {
      const instance = rule.instance?.(observations.event);
      if (rule.instance !== undefined && !keySchema.safeParse(instance).success) {
        report(target, rule, "invalidResult");
        return;
      }
      const stateKey = JSON.stringify([rule.groupId ?? rule.id, ownerId, instance]),
        prior = target.logRuleState.get(stateKey),
        result =
          prior === undefined && target.logRuleState.size >= maximumOwnedEntries
            ? "invalidResult"
            : admit(rule, observations, prior, target);
      if (result === "invalidResult") {
        report(target, rule, result);
        return;
      }
      if (result === undefined || target.sequence === undefined) {
        return;
      }
      const { localState, sharedState, suppressUntilMs, ...schedule } = result,
        task = {
          ...schedule,
          event: observations.event,
          ownerId,
          roundGroup,
          order: rule.order ?? order,
          invocation: target.invocationOffset + order,
          rule,
          stateKey,
          sequence: target.sequence,
        };
      const committed = commitRoundTask(target, task, localState, sharedState);
      if (committed === undefined) {
        return;
      }
      if (committed.sharedState !== undefined) {
        target.sharedState = committed.sharedState;
        target.logRuleState.set(stateKey, {
          suppressUntilMs,
          ownerId,
          roundGroup,
          localState: committed.localState,
        });
      }
      acceptBoundaries(target, rule);
    } catch {
      report(target, rule, "exception");
    }
  },
  rootScope = (frame: Session) =>
    frame.structured?.frame.scopes.find((scope) => scope.parentId === undefined),
  // A clock anchor does not own log state: observation may precede the timeline.
  mechanicOwner = (current: Session, previous: Session, rootId: string | undefined) => {
    if (
      current.zoneId !== current.encounter.zoneId ||
      current.sourceChange === "player-invalidated" ||
      current.sourceChange === "reset" ||
      current.sourceChange === "source-lost" ||
      current.encounterReset === "ended" ||
      (rootId === undefined &&
        current.structured !== undefined &&
        (current.encounterReset === "combat-entered" ||
          (current.encounterReset !== "replaced" && current.structured.frame.cleared)))
    ) {
      return undefined;
    }
    if (current.encounterReset === undefined && previous.mechanicOwner !== undefined) {
      return previous.mechanicOwner;
    }
    const event = current.logEvent,
      observed =
        event !== undefined &&
        current.encounter.encounterLogRules.some(
          (rule) =>
            rule.scope === "encounter" &&
            encounterLogRule.matchingEvent(event, current.actionObservation?.execution, rule.on) !==
              undefined,
        );
    return rootId !== undefined || observed
      ? JSON.stringify(["encounter", current.sequence])
      : undefined;
  },
  compareDeadlines = (left: Task, right: Task) =>
    left.dueMs - right.dueMs || left.order - right.order || left.sequence - right.sequence,
  receive = (target: Session, rootId: string | undefined, phaseId: string | undefined) => {
    const { logEvent, actionObservation } = target;
    if (
      logEvent !== undefined &&
      target.zoneId === target.encounter.zoneId &&
      target.sourceChange !== "player-invalidated"
    ) {
      const row = freeze(contentEvent(logEvent), true),
        execution =
          actionObservation?.execution && freeze(contentEvent(actionObservation.execution), true),
        observations = {
          context: target.triggerContext,
          nowMs: target.elapsedMs,
          world: world.queries(target.world, target.elapsedMs, target.positionSequenceFloor),
        };
      target.logRuleTasks = target.logRuleTasks.filter(
        (task) =>
          !cancel(target, row, task) &&
          (execution === undefined || !cancel(target, execution, task)),
      );
      for (const [order, rule] of target.encounter.encounterLogRules.entries()) {
        const owners = { encounter: rootId, phase: phaseId, territory: territoryOwner(target) },
          owner = owners[rule.scope],
          roundGroup = mechanicRounds.admit(target.rounds, rule.groupId),
          event = encounterLogRule.matchingEvent(row, execution, rule.on);
        if (
          owner !== undefined &&
          event !== undefined &&
          roundGroup !== null &&
          (rule.phases === undefined ||
            rule.phases.some((phase) => phase === target.structured?.frame.phaseId))
        ) {
          accept(target, rule, order, owner, roundGroup, { ...observations, event });
        }
      }
    }
  },
  initializeEncounter = (target: Session) => {
    const { initialState } = target.encounter;
    if (initialState === undefined) {
      return emptyState;
    }
    try {
      const parsed = schemas.sharedStateSchema.safeParse(initialState());
      if (parsed.success) {
        return freeze(parsed.data, true);
      }
      target.contentFailures.push({
        hook: "initialState",
        messageKey: "initialState",
        reason: "invalidResult",
      });
    } catch {
      target.contentFailures.push({
        hook: "initialState",
        messageKey: "initialState",
        reason: "exception",
      });
    }
    // Keep the timeline running, but never pass an invalid snapshot to typed hooks.
    return undefined;
  },
  receiveQuery = (
    target: Session,
    event: Extract<ReturnType<typeof prepare>, { kind: "positionQueryResult" }>,
  ) => {
    const task = target.logRuleTasks.find((item) => item.query?.id === event.requestId);
    if (task?.query === undefined || event.sequence <= task.query.issuedSequence) {
      return;
    }
    const { request } = task.query;
    const outcome = validatePositionResult(request, event.result, target.elapsedMs);
    if (outcome.kind === "stale" && !("targetName" in request)) {
      trace(target, task, "query", "stale");
      return;
    }
    target.logRuleTasks = target.logRuleTasks.filter((item) => item !== task);
    // The continuation's clock is the reply receipt, not the timeout.
    settle(target, target, { ...task, dueMs: target.elapsedMs }, freeze(outcome, true));
  },
  settleScheduled = (target: Session, task: Task) => {
    if (!target.logRuleTasks.includes(task)) {
      return;
    }
    target.logRuleTasks = target.logRuleTasks.filter((pending) => pending !== task);
    settle(target, target, task);
  },
  finishInput = (target: Session, event: ReturnType<typeof prepare>) => {
    if (event.kind === "positionQueryResult") {
      receiveQuery(target, event);
    }
    if (target.inputKind === "tick") {
      // Records at the deadline can remove or replace a task until a tick closes that instant.
      const due = target.logRuleTasks.filter((task) => task.dueMs === target.elapsedMs);
      due.sort(compareDeadlines);
      for (const task of due) {
        settleScheduled(target, task);
      }
    }
    // A later rule in the same frame can replace a newly issued request.
    target.positionRequests = target.positionRequests.filter(({ requestId }) =>
      target.logRuleTasks.some((task) => task.query?.id === requestId),
    );
  },
  advanceEarlier = (
    previous: Session,
    current: Session,
    sameEncounter: boolean,
    timeline: TimelineCues,
  ) => {
    // A territory task can outlive an encounter, but explicit reset/source loss clears its ledger.
    const retained = sameEncounter
        ? previous
        : {
            ...current,
            logRuleTasks: current.logRuleTasks.filter((task) => task.rule.scope === "territory"),
          },
      due = retained.logRuleTasks.filter((task) => task.dueMs < current.elapsedMs),
      cues = current.pending.filter(
        ({ outputId, dueMs, scope }) =>
          outputId !== undefined &&
          dueMs < current.elapsedMs &&
          (sameEncounter || scope === "territory"),
      );
    if (
      due.length === 0 &&
      cues.length === 0 &&
      (timeline === undefined || timeline.firstAtMs >= current.elapsedMs)
    ) {
      return undefined;
    }
    // Settle in the old scopes and world before applying the record at the end of this interval.
    const logical: Session = {
      ...previous,
      elapsedMs: current.elapsedMs,
      sequence: current.sequence,
      pending: cues,
      alertChanges: [],
      contentFailures: [],
      ruleTrace: [],
      positionRequests: [],
      logRuleTasks: [...retained.logRuleTasks],
      logRuleState: new Map(retained.logRuleState),
      outputOwners: new Map(retained.outputOwners),
    };
    const active = (ownerId: string) => owns(previous, ownerId) || owns(current, ownerId);
    // A timed-out attempt can schedule expiry later in this same sparse interval.
    for (;;) {
      const scheduled = logical.logRuleTasks.filter((task) => task.dueMs < current.elapsedMs);
      scheduled.sort(compareDeadlines);
      const task = scheduled[0];
      if (task === undefined) {
        break;
      }
      timeline?.through(logical, task.dueMs);
      deliverKeyedCues(logical, active, task.dueMs);
      settleScheduled(logical, task);
    }
    timeline?.through(logical, current.elapsedMs - 1);
    deliverKeyedCues(logical, active, current.elapsedMs - 1);
    return logical;
  },
  projectOwned = (
    current: Session,
    earlier: Session | undefined,
    active: (ownerId: string) => boolean,
  ) => {
    const owned = earlier ?? current,
      outputOwners = new Map(
        [...owned.outputOwners].filter(([, output]) => active(output.ownerId)),
      ),
      target = {
        ...current,
        outputOwners,
        alertChanges:
          earlier?.alertChanges.filter(
            (change) => change.kind === "retract" || outputOwners.get(change.id)?.active === true,
          ) ?? [],
        positionRequests: earlier?.positionRequests ?? [],
        contentFailures: [...current.contentFailures, ...(earlier?.contentFailures ?? [])],
        ruleTrace: [...(earlier?.ruleTrace ?? []), ...current.ruleTrace],
        logRuleState: new Map([...owned.logRuleState].filter(([, value]) => active(value.ownerId))),
        logRuleTasks: owned.logRuleTasks.filter((task) => active(task.ownerId)),
        pending: [
          ...current.pending.filter(
            ({ outputId, dueMs }) =>
              earlier === undefined || outputId === undefined || dueMs >= current.elapsedMs,
          ),
          ...(earlier?.pending ?? []),
        ],
      };
    return target;
  },
  applyEncounterLogRules = (
    current: Session,
    previous: Session,
    event: ReturnType<typeof prepare>,
    timeline: TimelineCues,
  ): Session => {
    if (
      current.encounter.encounterLogRules.length === 0 &&
      current.encounter.initialState === undefined &&
      !current.encounter.timelineTriggers.some(({ outputId }) => outputId !== undefined)
    ) {
      timeline?.through(current, current.elapsedMs - 1, previous);
      timeline?.finish(current);
      return current.positionRequests.length === 0 ? current : { ...current, positionRequests: [] };
    }
    const root = rootScope(current),
      phase =
        root === undefined
          ? undefined
          : current.structured?.frame.scopes.find((scope) => scope.parentId === root.id),
      owner = mechanicOwner(current, previous, root?.id),
      active = (ownerId: string) =>
        ownerId === owner ||
        ownerId === territoryOwner(current) ||
        current.structured?.frame.scopes.some(({ id }) => id === ownerId) === true,
      sameEncounter = owner !== undefined && owner === previous.mechanicOwner,
      earlier = advanceEarlier(previous, current, sameEncounter, timeline),
      target = projectOwned(current, earlier, active);
    target.mechanicOwner = owner;
    for (const task of (earlier ?? previous).logRuleTasks) {
      if (!active(task.ownerId)) {
        trace(target, task, "cancel", "ownerClosed");
      }
    }
    retractClosedOutputs(target, previous);
    if (sameEncounter) {
      target.sharedState = (earlier ?? current).sharedState;
    } else {
      target.sharedState = owner === undefined ? emptyState : initializeEncounter(target);
      target.rounds = mechanicRounds.clear(target.rounds);
    }
    if (target.sharedState !== undefined) {
      receive(target, owner, phase?.id);
    }
    timeline?.finish(target);
    deliverKeyedCues(target, active);
    finishInput(target, event);
    return target;
  };

export { applyEncounterLogRules };
