import { type PositionOutcome, positionQuery } from "$src/engine/input/position-query";
import { world } from "$src/engine/world/world";
import { freeze } from "immer";

import { encounterLogRule } from "./encounter-log-rule";
import type { prepare } from "./session-input";
import { sessionSchemas as schemas } from "./session-schema";
import { sessionState } from "./session-state";

type Session = ReturnType<typeof sessionState.create>;
type Task = Session["logRuleTasks"][number];
type Rule = Task["rule"];
type Observations = Omit<Parameters<NonNullable<Rule["condition"]>>[0], "localState" | "state">;
type RuleState = NonNullable<ReturnType<Session["logRuleState"]["get"]>>;

const keySchema = schemas.valuesSchema.keyType,
  emptyState = Object.freeze({}),
  maximumOwnedEntries = 4096,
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
  readState = (input: unknown) => {
    const result = schemas.valuesSchema.safeParse(input);
    return result.success ? Object.freeze(result.data) : undefined;
  },
  prepareSchedule = (
    rule: Rule,
    continuation: Parameters<NonNullable<Rule["guard"]>>[0],
    elapsedMs: number,
  ) => {
    const delayMs =
        typeof rule.delayMs === "function" ? rule.delayMs(continuation) : (rule.delayMs ?? 0),
      dueMs = elapsedMs + delayMs,
      taskKey = rule.task?.key(continuation);
    if (
      !Number.isSafeInteger(delayMs) ||
      delayMs < 0 ||
      !Number.isSafeInteger(dueMs) ||
      (rule.task !== undefined && !keySchema.safeParse(taskKey).success)
    ) {
      return "invalidResult";
    }
    return { taskKey, dueMs };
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
    const schedule = prepareSchedule(
      rule,
      Object.freeze({ ...captured, capture: Object.freeze(capture.data) }),
      target.elapsedMs,
    );
    return typeof schedule === "string"
      ? schedule
      : {
          ...schedule,
          localState: context.localState,
          capture: Object.freeze(capture.data),
          sharedState,
        };
  },
  suppressionDeadline = (
    rule: Rule,
    context: Parameters<NonNullable<Rule["condition"]>>[0],
    atMs: number,
  ) => {
    const duration =
        typeof rule.suppressMs === "function" ? rule.suppressMs(context) : (rule.suppressMs ?? 0),
      deadline = atMs + duration;
    return Number.isSafeInteger(duration) && duration >= 0 && Number.isSafeInteger(deadline)
      ? deadline
      : "invalidResult";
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
    if (typeof common !== "boolean" || typeof admitted !== "boolean") {
      return "invalidResult";
    }
    if (!admitted) {
      return undefined;
    }
    const suppressUntilMs = suppressionDeadline(rule, context, elapsedMs);
    if (typeof suppressUntilMs === "string") {
      return suppressUntilMs;
    }
    const localState = rule.preRun === undefined ? initial : readState(rule.preRun(context));
    if (localState === undefined) {
      return "invalidResult";
    }
    const result = prepareContinuation(rule, Object.freeze({ ...context, localState }), target);
    return typeof result === "string" ? result : { ...result, suppressUntilMs };
  },
  requestPositions = (
    task: Task,
    context: Parameters<NonNullable<Rule["request"]>>[0],
    elapsedMs: number,
    issuedSequence: number,
  ) => {
    const watch =
      task.watch ??
      (task.rule.watch === undefined
        ? undefined
        : { expiresMs: task.dueMs + task.rule.watch.timeoutMs, attempt: 0 });
    if (watch !== undefined && !Number.isSafeInteger(watch.expiresMs)) {
      return "invalidResult";
    }
    if (watch !== undefined && elapsedMs >= watch.expiresMs) {
      return "watchExpired";
    }
    const request = task.rule.request?.(context);
    if (request === undefined) {
      return watch === undefined ? undefined : "invalidResult";
    }
    const parsed = positionQuery.request.safeParse(request);
    if (!parsed.success || !Number.isSafeInteger(elapsedMs + parsed.data.timeoutMs)) {
      return "invalidResult";
    }
    return {
      ...task,
      dueMs: Math.min(elapsedMs + parsed.data.timeoutMs, watch?.expiresMs ?? Infinity),
      watch,
      query: {
        // A late reply from a previous attempt cannot satisfy a retry.
        id: `${task.sequence}:${task.invocation}${watch === undefined ? "" : `:${watch.attempt}`}`,
        request: Object.freeze(parsed.data),
        issuedSequence,
      },
    };
  },
  continueWatch = (
    task: Task,
    context: Parameters<NonNullable<Rule["guard"]>>[0],
    elapsedMs: number,
  ) => {
    const { watch, rule } = task;
    if (watch === undefined || rule.watch === undefined) {
      return undefined;
    }
    const matched =
      (context.query?.kind === "positions" || context.query?.kind === "distance") &&
      rule.watch.until(context);
    if (typeof matched !== "boolean") {
      return "invalidResult";
    }
    if (matched) {
      return undefined;
    }
    const dueMs = elapsedMs + rule.watch.intervalMs;
    if (dueMs >= watch.expiresMs) {
      return "watchExpired";
    }
    const { query: _query, ...scheduled } = task;
    return { retry: { ...scheduled, dueMs, watch: { ...watch, attempt: watch.attempt + 1 } } };
  },
  outputKey = (owner: string, id: string) => JSON.stringify(["encounter", owner, id]),
  territoryOwner = (target: Session) =>
    target.zoneId === target.encounter.zoneId && !target.playerInvalidated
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
  prepareAlert = (task: Task, snapshot: Session, values: RuleState["localState"] | undefined) => {
    const { rule } = task;
    if (rule.alert === undefined) {
      return undefined;
    }
    const authorOrder = alertOrder(task, snapshot);
    return {
      ...sessionState.createAlert(
        task.dueMs,
        rule.alert.messageKey,
        rule.alert,
        rule.alert.instruction,
      ),
      ...(values === undefined ? {} : { values }),
      scope: rule.scope,
      ...(authorOrder === undefined ? {} : { authorOrder }),
    };
  },
  validOutputs = (
    snapshot: Session,
    task: Task,
    transition: ReturnType<typeof schemas.postRunSchema.parse>,
    outputId: string | undefined,
  ) => {
    const ids = new Set(outputId === undefined ? [] : [outputId]),
      messages = task.rule.outputMessages ?? {};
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
      transition = schemas.postRunSchema.safeParse(result === undefined ? {} : result);
    if (
      !transition.success ||
      (rule.scope === "territory" &&
        Object.entries(transition.data).some(
          ([key, value]) => value !== undefined && key === "state",
        )) ||
      (transition.data.state !== undefined && snapshot.encounter.initialState === undefined) ||
      !validOutputs(snapshot, task, transition.data, outputId)
    ) {
      return "invalidResult";
    }
    return {
      alert: prepareAlert(task, snapshot, rule.resolve === undefined ? undefined : values.data),
      outputId,
      transition: transition.data,
    };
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
    const context = Object.freeze({
        context: snapshot.context,
        event: task.event,
        nowMs: task.dueMs,
        capture: task.capture,
        localState,
        state: rule.scope === "territory" ? undefined : snapshot.sharedState,
        ...(query === undefined ? {} : { query }),
        world: world.queries(snapshot.world, task.dueMs),
      }),
      relevant = rule.guard === undefined ? true : rule.guard(context);
    if (typeof relevant !== "boolean") {
      return "invalidResult";
    }
    if (!relevant) {
      return undefined;
    }
    const continued =
      query === undefined
        ? requestPositions(task, context, elapsedMs, issuedSequence)
        : continueWatch(task, context, elapsedMs);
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
  upsert = (
    target: Session,
    ownerId: string,
    key: string,
    alert: ReturnType<typeof sessionState.createAlert>,
  ) => {
    const id = outputKey(ownerId, key),
      correction = target.outputOwners.has(id);
    target.outputOwners.set(id, { ownerId, active: true });
    target.alertChanges.push({
      id,
      kind: "upsert",
      alert: correction ? { ...alert, speechKey: undefined, sound: undefined } : alert,
    });
  },
  emitDecisionAlerts = (
    target: Session,
    task: Task,
    alerts: NonNullable<ReturnType<typeof schemas.postRunSchema.parse>["alerts"]>,
    active: boolean,
  ) => {
    const authorOrder = alertOrder(task, target);
    for (const { id, messageKey, instruction, values, ...options } of alerts) {
      const alert = sessionState.createAlert(task.dueMs, messageKey, options, instruction);
      alert.scope = task.rule.scope;
      if (values !== undefined) {
        alert.values = values;
      }
      if (id === undefined) {
        target.pending.push(authorOrder === undefined ? alert : { ...alert, authorOrder });
      } else if (active) {
        upsert(target, task.ownerId, id, alert);
      }
    }
  },
  applyDecision = (
    target: Session,
    task: Task,
    decision: Exclude<ReturnType<typeof prepareDecision>, string>,
  ) => {
    const { alert, outputId, transition } = decision,
      active = owns(target, task.ownerId);
    if (active) {
      for (const id of transition.retract ?? []) {
        const key = outputKey(task.ownerId, id);
        if (target.outputOwners.get(key)?.active === true) {
          target.outputOwners.set(key, { ownerId: task.ownerId, active: false });
          target.alertChanges.push({ id: key, kind: "retract" });
        }
      }
      if (transition.cancelTasks !== undefined) {
        const keys = new Set(transition.cancelTasks);
        target.logRuleTasks = target.logRuleTasks.filter((pending) => {
          if (
            pending.stateKey === task.stateKey &&
            pending.taskKey !== undefined &&
            keys.has(pending.taskKey)
          ) {
            trace(target, pending, "cancel", "postRun", task.dueMs);
            return false;
          }
          return true;
        });
      }
      if (alert !== undefined && outputId !== undefined) {
        upsert(target, task.ownerId, outputId, alert);
      }
    }
    if (alert !== undefined && outputId === undefined) {
      target.pending.push(alert);
    }
    if (transition.alerts !== undefined) {
      emitDecisionAlerts(target, task, transition.alerts, active);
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
      target.positionRequests.push({ ...task.query.request, requestId: task.query.id });
    }
    return true;
  },
  finish = (target: Session, task: Task, outcome: ReturnType<typeof resolve>) => {
    if (outcome === "watchExpired") {
      trace(target, task, "query", "watchExpired", task.dueMs);
      return true;
    }
    if (typeof outcome === "string") {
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
    applyDecision(target, task, outcome);
    trace(target, task, "resolve", outcome.transition.diagnostic ?? "committed", task.dueMs);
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
        typeof resolved === "object" &&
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
    if (matcher === undefined || !encounterLogRule.matches(event, matcher.on)) {
      return false;
    }
    try {
      const result = matcher.matches(
        Object.freeze({ event, original: task.event, capture: task.capture, key: task.taskKey }),
      );
      if (typeof result === "boolean") {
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
    const tasks = target.logRuleTasks.filter(
      (other) =>
        task.taskKey === undefined ||
        other.stateKey !== task.stateKey ||
        other.taskKey !== task.taskKey,
    );
    if (task.rule.task?.policy === "once" && tasks.length !== target.logRuleTasks.length) {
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
      return typeof outcome === "object" && "transition" in outcome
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
  accept = (
    target: Session,
    rule: Rule,
    order: number,
    ownerId: string,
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
      if (typeof result === "string") {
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
          order: rule.order ?? order,
          invocation: target.invocationOffset + order,
          rule,
          stateKey,
          sequence: target.sequence,
        };
      const committed = commitTask(target, task, localState, sharedState);
      if (committed === undefined) {
        return;
      }
      if (committed.sharedState !== undefined) {
        target.sharedState = committed.sharedState;
        target.logRuleState.set(stateKey, {
          suppressUntilMs,
          ownerId,
          localState: committed.localState,
        });
      }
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
      current.playerInvalidated ||
      current.inputKind === "reset" ||
      current.inputKind === "sourceLost" ||
      current.encounterReset === "ended" ||
      (current.encounterReset !== "replaced" &&
        rootId === undefined &&
        current.structured?.frame.cleared === true)
    ) {
      return undefined;
    }
    if (current.encounterReset !== "replaced" && previous.mechanicOwner !== undefined) {
      return previous.mechanicOwner;
    }
    const event = current.logEvent,
      observed =
        event !== undefined &&
        current.encounter.encounterLogRules.some(
          (rule) => rule.scope === "encounter" && encounterLogRule.matches(event, rule.on),
        );
    return rootId !== undefined || observed
      ? JSON.stringify(["encounter", current.sequence])
      : undefined;
  },
  compareDeadlines = (left: Task, right: Task) =>
    left.dueMs - right.dueMs || left.order - right.order || left.sequence - right.sequence,
  receive = (target: Session, rootId: string | undefined, phaseId: string | undefined) => {
    const { logEvent } = target;
    if (
      logEvent !== undefined &&
      target.zoneId === target.encounter.zoneId &&
      !target.playerInvalidated
    ) {
      const event = freeze({ ...logEvent }, true),
        observations = {
          context: target.context,
          event,
          nowMs: target.elapsedMs,
          world: world.queries(target.world, target.elapsedMs),
        };
      target.logRuleTasks = target.logRuleTasks.filter((task) => !cancel(target, event, task));
      for (const [order, rule] of target.encounter.encounterLogRules.entries()) {
        const owners = { encounter: rootId, phase: phaseId, territory: territoryOwner(target) },
          owner = owners[rule.scope];
        if (
          owner !== undefined &&
          (rule.phases === undefined ||
            rule.phases.some((phase) => phase === target.structured?.frame.phaseId)) &&
          encounterLogRule.matches(event, rule.on)
        ) {
          accept(target, rule, order, owner, observations);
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
    target.logRuleTasks = target.logRuleTasks.filter((item) => item !== task);
    const { request } = task.query,
      { result } = event,
      stale = (sampledAtMs: number) =>
        sampledAtMs > target.elapsedMs || target.elapsedMs - sampledAtMs > request.maxAgeMs;
    let outcome: PositionOutcome = result;
    if (result.kind === "positions") {
      const ids = new Set(result.positions.map(({ actorId }) => actorId));
      if (
        !("actorIds" in request) ||
        ids.size !== result.positions.length ||
        ids.size !== request.actorIds.length ||
        request.actorIds.some((id) => !ids.has(id))
      ) {
        outcome = { kind: "unavailable" };
      } else if (result.positions.some(({ sampledAtMs }) => stale(sampledAtMs))) {
        outcome = { kind: "stale" };
      } else {
        outcome = freeze(result, true);
      }
    } else if (result.kind === "distance") {
      if (!("targetName" in request)) {
        outcome = { kind: "unavailable" };
      } else {
        outcome = stale(result.sampledAtMs) ? { kind: "stale" } : Object.freeze(result);
      }
    }
    // The continuation's clock is the reply receipt, not the timeout.
    settle(target, target, { ...task, dueMs: target.elapsedMs }, outcome);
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
  retractClosedOutputs = (target: Session, previous: Session) => {
    for (const [id, output] of previous.outputOwners) {
      if (
        output.active &&
        !target.outputOwners.has(id) &&
        !target.alertChanges.some((change) => change.id === id && change.kind === "retract")
      ) {
        target.alertChanges.push({ id, kind: "retract" });
      }
    }
  },
  deliverKeyedCues = (
    target: Session,
    active: (id: string) => boolean,
    throughMs = target.elapsedMs,
  ) => {
    target.pending = target.pending.filter(({ outputId, timelineOwner, dueMs, ...alert }) => {
      if (outputId === undefined || timelineOwner === undefined || dueMs > throughMs) {
        return true;
      }
      if (active(timelineOwner.scopeId)) {
        const key = outputKey(timelineOwner.scopeId, outputId);
        if (target.outputOwners.has(key) || target.outputOwners.size < maximumOwnedEntries) {
          upsert(target, timelineOwner.scopeId, outputId, { ...alert, dueMs, timelineOwner });
        }
      }
      return false;
    });
  },
  advanceEarlier = (previous: Session, current: Session) => {
    const due = previous.logRuleTasks.filter((task) => task.dueMs < current.elapsedMs),
      cues = current.pending.filter(
        ({ outputId, dueMs }) => outputId !== undefined && dueMs < current.elapsedMs,
      );
    if (due.length === 0 && cues.length === 0) {
      return undefined;
    }
    due.sort(compareDeadlines);
    // Settle in the old scopes and world before applying the record at the end of this interval.
    const logical = {
      ...previous,
      elapsedMs: current.elapsedMs,
      sequence: current.sequence,
      pending: cues,
      alertChanges: [] as Session["alertChanges"],
      contentFailures: [] as Session["contentFailures"],
      ruleTrace: [] as Session["ruleTrace"],
      positionRequests: [] as Session["positionRequests"],
      logRuleTasks: [...previous.logRuleTasks],
      logRuleState: new Map(previous.logRuleState),
      outputOwners: new Map(previous.outputOwners),
    };
    const active = (ownerId: string) => owns(previous, ownerId) || owns(current, ownerId);
    for (const task of due) {
      deliverKeyedCues(logical, active, task.dueMs);
      settleScheduled(logical, task);
    }
    deliverKeyedCues(logical, active);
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
  ): Session => {
    if (
      current.encounter.encounterLogRules.length === 0 &&
      current.encounter.initialState === undefined &&
      !current.encounter.timelineTriggers.some(({ outputId }) => outputId !== undefined)
    ) {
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
      earlier = sameEncounter ? advanceEarlier(previous, current) : undefined,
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
    }
    if (target.sharedState !== undefined) {
      receive(target, owner, phase?.id);
    }
    deliverKeyedCues(target, active);
    finishInput(target, event);
    return target;
  };

export { applyEncounterLogRules };
