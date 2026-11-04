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
type Observations = Omit<Parameters<NonNullable<Rule["condition"]>>[0], "state" | "fight">;
type RuleState = NonNullable<ReturnType<Session["logRuleState"]["get"]>>;
type Collection = (fight: NonNullable<Session["fight"]>, state: RuleState["state"]) => void;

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
    context: Parameters<NonNullable<Rule["updateFight"]>>[0],
    target: Session,
    commitCollection: Collection,
  ) => {
    const collected = rule.collect?.(context),
      hasUpdate = rule.updateFight !== undefined || rule.collect !== undefined,
      next = hasUpdate
        ? schemas.fightStateSchema.safeParse(
            rule.updateFight === undefined ? collected?.fight : rule.updateFight(context),
          )
        : { success: true as const, data: context.fight };
    if (!next.success) {
      return "invalidResult";
    }
    const fight = freeze(next.data, true),
      captured = Object.freeze({ ...context, fight }),
      authoredCapture = rule.capture === undefined ? collected?.capture : rule.capture(captured),
      capture =
        authoredCapture === undefined && rule.capture === undefined
          ? { success: true as const, data: emptyState }
          : schemas.captureSchema.safeParse(authoredCapture);
    if (!capture.success) {
      return "invalidResult";
    }
    if (rule.collect !== undefined) {
      commitCollection(fight, context.state);
    }
    const schedule = prepareSchedule(
      rule,
      Object.freeze({ ...captured, capture: Object.freeze(capture.data) }),
      target.elapsedMs,
    );
    return typeof schedule === "string"
      ? schedule
      : { ...schedule, state: context.state, capture: Object.freeze(capture.data), fight };
  },
  admit = (
    rule: Rule,
    observations: Observations,
    previous: RuleState | undefined,
    target: Session,
    commitCollection: Collection,
  ) => {
    const { elapsedMs, fight } = target;
    if (
      fight === undefined ||
      (rule.suppressMs !== undefined &&
        previous !== undefined &&
        elapsedMs - previous.lastAcceptedMs < rule.suppressMs)
    ) {
      return undefined;
    }
    const initial =
      previous?.state ??
      (rule.initialState === undefined ? emptyState : readState(rule.initialState()));
    if (initial === undefined) {
      return "invalidResult";
    }
    const context = Object.freeze({ ...observations, state: initial, fight }),
      common = rule.groupCondition === undefined ? true : rule.groupCondition(context),
      admitted = common && (rule.condition === undefined ? true : rule.condition(context));
    if (typeof common !== "boolean" || typeof admitted !== "boolean") {
      return "invalidResult";
    }
    if (!admitted) {
      return undefined;
    }
    const state = rule.preRun === undefined ? initial : readState(rule.preRun(context));
    if (state === undefined) {
      return "invalidResult";
    }
    return prepareContinuation(
      rule,
      Object.freeze({ ...context, state }),
      target,
      commitCollection,
    );
  },
  requestPositions = (
    task: Task,
    context: Parameters<NonNullable<Rule["request"]>>[0],
    elapsedMs: number,
    issuedSequence: number,
  ) => {
    const request = task.rule.request?.(context);
    if (request === undefined) {
      return undefined;
    }
    const parsed = positionQuery.request.safeParse(request);
    if (!parsed.success || !Number.isSafeInteger(elapsedMs + parsed.data.timeoutMs)) {
      return "invalidResult";
    }
    return {
      ...task,
      dueMs: elapsedMs + parsed.data.timeoutMs,
      query: {
        id: `${task.sequence}:${task.invocation}`,
        request: Object.freeze(parsed.data),
        issuedSequence,
      },
    };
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
  prepareAlert = (task: Task, snapshot: Session, values: RuleState["state"] | undefined) => {
    const { rule } = task;
    if (rule.alert === undefined) {
      return undefined;
    }
    return {
      ...sessionState.createAlert(task.dueMs, rule.alert.messageKey, rule.alert),
      values,
      authorOrder:
        rule.order === undefined || snapshot.sequence === undefined
          ? undefined
          : { sequence: snapshot.sequence, order: rule.order },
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
        ids.has(alert.id) ||
        keys.some(
          (key) =>
            !Object.hasOwn(messages, key) ||
            messages[key]?.some((parameter) => !Object.hasOwn(alert.values ?? {}, parameter)) ===
              true,
        )
      ) {
        return false;
      }
      ids.add(alert.id);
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
      (transition.data.fight !== undefined && snapshot.encounter.initialFight === undefined) ||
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
    state: RuleState["state"],
    snapshot: Session,
    elapsedMs: number,
    issuedSequence: number,
    query?: PositionOutcome,
  ) => {
    const { rule } = task;
    if (snapshot.fight === undefined) {
      return undefined;
    }
    const context = Object.freeze({
        event: task.event,
        nowMs: task.dueMs,
        capture: task.capture,
        state,
        fight: snapshot.fight,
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
    const requested =
      query === undefined ? requestPositions(task, context, elapsedMs, issuedSequence) : undefined;
    if (requested !== undefined) {
      return requested;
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
      for (const output of transition.alerts ?? []) {
        upsert(target, task.ownerId, output.id, {
          ...sessionState.createAlert(task.dueMs, output.messageKey, output),
          values: output.values,
        });
      }
    }
    if (alert !== undefined && outputId === undefined) {
      target.pending.push(alert);
    }
  },
  finish = (target: Session, task: Task, outcome: ReturnType<typeof resolve>) => {
    if (typeof outcome === "string") {
      trace(target, task, "resolve", outcome, task.dueMs);
      report(target, task.rule, outcome);
      return false;
    }
    if (outcome === undefined) {
      trace(target, task, "resolve", "guard", task.dueMs);
      return true;
    }
    if ("query" in outcome) {
      if (target.logRuleTasks.length >= maximumOwnedEntries) {
        report(target, task.rule, "invalidResult");
        return false;
      }
      if (!owns(target, outcome.ownerId)) {
        return true;
      }
      target.logRuleTasks.push(outcome);
      trace(target, task, "query", "issued");
      target.positionRequests.push({ ...outcome.query.request, requestId: outcome.query.id });
    } else {
      applyDecision(target, task, outcome);
      trace(target, task, "resolve", outcome.transition.diagnostic ?? "committed", task.dueMs);
    }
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
        prior.state,
        active ? { ...snapshot, fight: target.fight } : snapshot,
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
        const { state, fight } = resolved.transition;
        if (state !== undefined) {
          target.logRuleState.set(task.stateKey, { ...prior, state: Object.freeze(state) });
        }
        if (fight !== undefined) {
          target.fight = freeze(fight, true);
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
    state: RuleState["state"],
    fight: Session["fight"],
  ) => {
    const tasks = target.logRuleTasks.filter(
      (other) =>
        task.taskKey === undefined ||
        other.stateKey !== task.stateKey ||
        other.taskKey !== task.taskKey,
    );
    if (task.rule.task?.policy === "once" && tasks.length !== target.logRuleTasks.length) {
      return { state, fight };
    }
    if (task.dueMs === target.elapsedMs) {
      const outcome = resolve(
          task,
          state,
          { ...target, fight },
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
            state: Object.freeze(outcome.transition.state ?? state),
            fight: freeze(outcome.transition.fight ?? fight ?? emptyState, true),
          }
        : { state, fight };
    }
    if (tasks.length >= maximumOwnedEntries) {
      report(target, task.rule, "invalidResult");
      return undefined;
    }
    target.logRuleTasks = [...tasks, task];
    return { state, fight };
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
        commitCollection: Collection = (fight, state) => {
          target.fight = fight;
          target.logRuleState.set(stateKey, { lastAcceptedMs: target.elapsedMs, ownerId, state });
        },
        result =
          prior === undefined && target.logRuleState.size >= maximumOwnedEntries
            ? "invalidResult"
            : admit(rule, observations, prior, target, commitCollection);
      if (typeof result === "string") {
        report(target, rule, result);
        return;
      }
      if (result === undefined || target.sequence === undefined) {
        return;
      }
      const { state, fight, ...schedule } = result,
        task = {
          ...schedule,
          event: observations.event,
          ownerId,
          order: rule.order ?? order,
          invocation: order,
          rule,
          stateKey,
          sequence: target.sequence,
        };
      const committed = commitTask(target, task, state, fight);
      if (committed === undefined) {
        return;
      }
      if (committed.fight !== undefined) {
        commitCollection(committed.fight, committed.state);
      }
    } catch {
      report(target, rule, "exception");
    }
  },
  rootScope = (frame: Session) =>
    frame.structured?.frame.scopes.find((scope) => scope.parentId === undefined),
  // Pre-anchor evidence can belong to a mechanic before its timeline execution is observed.
  mechanicOwner = (current: Session, previous: Session, rootId: string | undefined) => {
    if (!current.encounter.collectBeforeStart) {
      return rootId;
    }
    const oldRoot = rootScope(previous)?.id;
    if (
      current.zoneId !== current.encounter.zoneId ||
      current.playerInvalidated ||
      current.inputKind === "reset" ||
      (rootId === undefined &&
        (oldRoot !== undefined || current.structured?.frame.cleared === true))
    ) {
      return undefined;
    }
    if (oldRoot === undefined || rootId === oldRoot) {
      return current.mechanicOwner ?? JSON.stringify(["mechanic", current.sequence]);
    }
    return JSON.stringify(["mechanic", current.sequence]);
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
          event,
          nowMs: target.elapsedMs,
          world: world.queries(target.world, target.elapsedMs),
        };
      target.logRuleTasks = target.logRuleTasks.filter((task) => !cancel(target, event, task));
      for (const [order, rule] of target.encounter.encounterLogRules.entries()) {
        const owners = { fight: rootId, phase: phaseId, territory: territoryOwner(target) },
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
  initializeFight = (target: Session) => {
    const { initialFight } = target.encounter;
    if (initialFight === undefined) {
      return emptyState;
    }
    try {
      const parsed = schemas.fightStateSchema.safeParse(initialFight());
      if (parsed.success) {
        return freeze(parsed.data, true);
      }
      target.contentFailures.push({
        hook: "initialFight",
        messageKey: "initialFight",
        reason: "invalidResult",
      });
    } catch {
      target.contentFailures.push({
        hook: "initialFight",
        messageKey: "initialFight",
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
      { result } = event;
    let outcome: PositionOutcome = result;
    if (result.kind === "positions") {
      const ids = new Set(result.positions.map(({ actorId }) => actorId));
      if (
        ids.size !== result.positions.length ||
        ids.size !== request.actorIds.length ||
        request.actorIds.some((id) => !ids.has(id))
      ) {
        outcome = { kind: "unavailable" };
      } else if (
        result.positions.some(
          ({ sampledAtMs }) =>
            sampledAtMs > target.elapsedMs || target.elapsedMs - sampledAtMs > request.maxAgeMs,
        )
      ) {
        outcome = { kind: "stale" };
      } else {
        outcome = freeze(result, true);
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
      current.encounter.initialFight === undefined &&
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
      sameFight = owner !== undefined && owner === previous.mechanicOwner,
      earlier = sameFight ? advanceEarlier(previous, current) : undefined,
      target = projectOwned(current, earlier, active);
    target.mechanicOwner = owner;
    for (const task of (earlier ?? previous).logRuleTasks) {
      if (!active(task.ownerId)) {
        trace(target, task, "cancel", "ownerClosed");
      }
    }
    retractClosedOutputs(target, previous);
    if (sameFight) {
      target.fight = (earlier ?? current).fight;
    } else {
      target.fight = owner === undefined ? emptyState : initializeFight(target);
    }
    if (target.fight !== undefined) {
      receive(target, owner, phase?.id);
    }
    deliverKeyedCues(target, active);
    finishInput(target, event);
    return target;
  };

export { applyEncounterLogRules };
