open SessionFrame
module Task = RuleTask
module Rounds = MechanicRounds
module Outputs = RuleOutputs
module Transition = RuleTransition
module Callbacks = RuleCallbacks
module Effects = RuleEffects
module Validate = RuleValidation

type scope = {id: string, parentId: option<string>}

@val @scope("Object") external freeze: 'value => 'value = "freeze"
@module("immer") external deepFreeze: ('value, @as(json`true`) _) => 'value = "freeze"
@val @scope("JSON") external encode: array<unknown> => string = "stringify"
external jsonString: string => unknown = "%identity"
external jsonMaybeString: option<string> => unknown = "%identity"
external jsonSequence: option<float> => unknown = "%identity"
@module("./RuleMatcher.res.js") @scope("encounterLogRule")
external matches: (Task.event, Task.matcher) => bool = "matches"
@module("./RuleMatcher.res.js") @scope("encounterLogRule")
external matchingEvent: (Task.event, option<'execution>, Task.matcher) => option<Task.event> =
  "matchingEvent"
@module("../input/PositionQuery.res.js")
external validatePosition: (
  Task.positionRequest,
  Task.positionResult,
  float,
) => Task.positionOutcome = "validatePositionResult"
@get external requestId: SessionInput.t => string = "requestId"
@get external positionResult: SessionInput.t => Task.positionResult = "result"
@get external scopes: SessionTimelineCues.frame => array<scope> = "scopes"
@get external phaseId: SessionTimelineCues.frame => option<string> = "phaseId"
@get external timelineCleared: SessionTimelineCues.frame => bool = "cleared"
external executionEvent: ActionExecutions.execution => Task.event = "%identity"
external cueSession: t => SessionTimelineCues.session = "%identity"

let inZone = (target: t) => target.zoneId == Some(target.encounter.zoneId)
let territoryOwner = target =>
  inZone(target) && target.sourceChange != Some(SessionLifecycle.PlayerInvalidated)
    ? Some("territory")
    : None
let scopeList = (target: t) =>
  target.structured->Option.mapOr([], timeline => scopes(timeline.frame))
let owns = (target, ownerId) =>
  target.mechanicOwner == Some(ownerId) ||
  territoryOwner(target) == Some(ownerId) ||
  scopeList(target)->Array.some(scope => scope.id == ownerId)

let executeTask = (target, execution, query) =>
  Effects.finish(target, execution, Callbacks.evaluate(target, execution, query))

let settle = (target: t, task: Task.t, outcome) =>
  switch target.logRuleState->Map.get(task.stateKey) {
  | Some(prior) if prior.ownerId == task.ownerId =>
    let active = owns(target, task.ownerId)
    try {
      let query = task.query->Option.map(_ => outcome->Option.getOr({Task.kind: "timeout"}))
      query->Option.forEach(outcome =>
        Effects.trace(target, task, "query", outcome.kind, task.dueMs)
      )
      let next = executeTask(
        target,
        {
          task,
          base: {localState: prior.localState, sharedState: target.sharedState},
          pending: target.logRuleTasks,
          active,
        },
        query,
      )
      if active {
        next->Option.forEach(next => {
          if next.localState !== prior.localState {
            target.logRuleState->Map.set(task.stateKey, {...prior, localState: next.localState})
          }
          target.sharedState = next.sharedState
        })
      }
    } catch {
    | _ =>
      Effects.trace(target, task, "resolve", "exception", task.dueMs)
      Effects.report(target, task.rule, "exception")
    }
  | _ => ()
  }

let cancellation = (task: Task.t) => task.rule.task->Option.flatMap(rule => rule.cancelOn)
let cancel = (target: t, event, task: Task.t) =>
  switch cancellation(task) {
  | Some(cancellation) =>
    switch cancellation.on {
    | Some(matcher) if matches(event, matcher) =>
      try {
        let context: Task.cause = {
          event,
          original: task.event,
          capture: task.capture,
          key: task.taskKey,
        }
        let result = cancellation.matches(freeze(context))
        if Validate.condition(result)->Option.isSome {
          if result {
            Effects.trace(target, task, "cancel", "event", target.elapsedMs)
          }
          result
        } else {
          Effects.report(target, task.rule, "invalidResult")
          false
        }
      } catch {
      | _ =>
        Effects.report(target, task.rule, "exception")
        false
      }
    | _ => false
    }
  | _ => false
  }

let commitTask = (target: t, task: Task.t, base) =>
  switch Transition.plan(
    target.logRuleTasks,
    task,
    Task.slot,
    task.dueMs == target.elapsedMs,
    Outputs.maximumOwnedEntries,
  ) {
  | KeepExisting => Some(base)
  | AtCapacity =>
    Effects.report(target, task.rule, "invalidResult")
    None
  | Schedule({pending}) =>
    target.logRuleTasks = pending
    Some(base)
  | RunNow({pending}) =>
    executeTask(target, {task, base, pending, active: owns(target, task.ownerId)}, None)
  }

let commitRoundTask = (target: t, task: Task.t, base) =>
  switch (task.rule.task->Option.flatMap(rule => rule.oncePerRound), task.roundGroup) {
  | (Some(true), Some(group)) =>
    let key = encode([jsonString(task.stateKey), jsonMaybeString(task.taskKey)])
    switch Rounds.reserve(target.rounds, group, key) {
    | Unavailable => None
    | AlreadyScheduled => Some(base)
    | Reserved({rounds}) =>
      let committed = commitTask(target, task, base)
      if committed->Option.isSome {
        target.rounds = rounds
      }
      committed
    }
  | _ => commitTask(target, task, base)
  }

let acceptBoundaries = (target: t, rule) => {
  let id = Task.triggerId(rule)
  SessionRoundWork.acceptBoundary(target, id)->Array.forEach(task =>
    Effects.trace(target, task, "cancel", "roundClosed", target.elapsedMs)
  )
  if target.cancellationTriggers->Set.has(id) {
    target.logRuleTasks =
      target.logRuleTasks->Array.filter(task => {
        let ids = cancellation(task)->Option.flatMap(cancel => cancel.triggerId)

        // Same-input admissions belong to the new invocation.
        if (
          Some(task.sequence) == target.sequence ||
            !(ids->Option.mapOr(false, ids => ids->Array.includes(id)))
        ) {
          true
        } else {
          Effects.trace(target, task, "cancel", "trigger", target.elapsedMs)
          false
        }
      })
  }
}

let accept = (
  target: t,
  rule: Task.definition,
  order,
  ownerId,
  roundGroup,
  observations: Task.observations,
) =>
  try {
    let instance = rule.instance->Option.flatMap(instance => instance(observations.event))
    if rule.instance->Option.isSome && !Validate.key(instance) {
      Effects.report(target, rule, "invalidResult")
    } else {
      let stateKey = encode([
        jsonString(Task.triggerId(rule)),
        jsonString(ownerId),
        jsonMaybeString(instance),
      ])
      let prior = target.logRuleState->Map.get(stateKey)
      let result =
        prior->Option.isNone && target.logRuleState->Map.size >= Outputs.maximumOwnedEntries
          ? Callbacks.Invalid
          : Callbacks.admit(rule, observations, prior, target)
      switch (result, target.sequence) {
      | (Callbacks.Invalid, _) => Effects.report(target, rule, "invalidResult")
      | (Callbacks.Admitted(result), Some(sequence)) =>
        let task: Task.t = {
          dueMs: result.dueMs,
          taskKey: result.taskKey,
          capture: result.capture,
          event: observations.event,
          ownerId,
          roundGroup,
          order: rule.order->Option.getOr(order),
          invocation: target.invocationOffset +. order,
          rule,
          stateKey,
          sequence,
        }
        commitRoundTask(
          target,
          task,
          {localState: result.localState, sharedState: result.sharedState},
        )->Option.forEach(committed => {
          if committed.sharedState->Option.isSome {
            target.sharedState = committed.sharedState
            target.logRuleState->Map.set(
              stateKey,
              {
                suppressUntilMs: result.suppressUntilMs,
                ownerId,
                roundGroup,
                localState: committed.localState,
              },
            )
          }
          acceptBoundaries(target, rule)
        })
      | _ => ()
      }
    }
  } catch {
  | _ => Effects.report(target, rule, "exception")
  }

let execution = (target: t) =>
  target.actionObservation->Option.flatMap(observed => observed.execution)
let mechanicOwner = (current: t, previous: t, rootId) =>
  switch SessionLifecycle.ownerAction({
    inZone: inZone(current),
    sourceChange: current.sourceChange,
    encounterReset: current.encounterReset,
    hasRootScope: rootId->Option.isSome,
    timelineCleared: current.structured->Option.map(timeline => timelineCleared(timeline.frame)),
    previousOwner: previous.mechanicOwner,
  }) {
  | Release => None
  | Keep => previous.mechanicOwner
  | Start => Some(encode([jsonString("encounter"), jsonSequence(current.sequence)]))
  | CheckLog =>
    let execution = execution(current)
    current.logEvent->Option.flatMap(event =>
      current.encounter.encounterLogRules->Array.some(rule =>
        rule.scope == "encounter" && matchingEvent(event, execution, rule.on)->Option.isSome
      )
        ? Some(encode([jsonString("encounter"), jsonSequence(current.sequence)]))
        : None
    )
  }

let receive = (target: t, rootId, phase) =>
  switch target.logEvent {
  | Some(logEvent)
    if inZone(target) && target.sourceChange != Some(SessionLifecycle.PlayerInvalidated) =>
    let row = logEvent->LogFields.contentEvent->deepFreeze
    let execution =
      execution(target)->Option.map(event =>
        event->LogFields.contentEvent->executionEvent->deepFreeze
      )
    let world = WorldState.queries(
      target.world,
      target.elapsedMs,
      Some(target.positionSequenceFloor),
    )
    target.logRuleTasks =
      target.logRuleTasks->Array.filter(task =>
        !cancel(target, row, task) &&
        !(execution->Option.mapOr(false, event => cancel(target, event, task)))
      )
    target.encounter.encounterLogRules->Array.forEachWithIndex((rule, order) => {
      let owner = switch rule.scope {
      | "encounter" => rootId
      | "phase" => phase
      | "territory" => territoryOwner(target)
      | _ => None
      }
      let admission = Rounds.admit(target.rounds, rule.groupId)
      let event = matchingEvent(row, execution, rule.on)
      let allowed = rule.phases->Option.mapOr(true, phases => {
        let currentPhase = target.structured->Option.flatMap(timeline => phaseId(timeline.frame))
        phases->Array.some(phase => Some(phase) == currentPhase)
      })
      switch (owner, event) {
      | (Some(owner), Some(event)) if allowed && admission != Rounds.Closed =>
        let roundGroup = admission == Rounds.Active ? rule.groupId : None
        accept(
          target,
          rule,
          Int.toFloat(order),
          owner,
          roundGroup,
          {context: target.triggerContext, nowMs: target.elapsedMs, world, event},
        )
      | _ => ()
      }
    })
  | _ => ()
  }

let receiveQuery = (target: t, event: SessionInput.t) => {
  let id = requestId(event)
  let result =
    target.logRuleTasks->Array.find(task =>
      task.query->Option.mapOr(false, query => query.id == id)
    )
  switch result {
  | None => ()
  | Some(task) =>
    switch task.query {
    | Some(query) if event.sequence > query.issuedSequence =>
      let outcome = validatePosition(query.request, positionResult(event), target.elapsedMs)
      if outcome.kind == "stale" && query.request.targetName->Option.isNone {
        Effects.trace(target, task, "query", "stale", target.elapsedMs)
      } else {
        target.logRuleTasks = target.logRuleTasks->Array.filter(other => other !== task)
        // Replies use their receipt time as the continuation clock.
        settle(target, {...task, dueMs: target.elapsedMs}, Some(deepFreeze(outcome)))
      }
    | _ => ()
    }
  }
}

let settleScheduled = (target: t, task) => {
  if target.logRuleTasks->Array.includes(task) {
    target.logRuleTasks = target.logRuleTasks->Array.filter(pending => pending !== task)
    settle(target, task, None)
  }
}

let finishInput = (target: t, event: SessionInput.t) => {
  if event.kind == "positionQueryResult" {
    receiveQuery(target, event)
  }
  if target.inputKind == Some("tick") {
    RuleSchedule.atTick(target.logRuleTasks, target.elapsedMs, Task.timing)->Array.forEach(
      settleScheduled(target, _),
    )
  }

  // A later rule on this frame can replace a newly issued request.
  target.positionRequests =
    target.positionRequests->Array.filter(request =>
      target.logRuleTasks->Array.some(task =>
        task.query->Option.mapOr(false, query => query.id == request.requestId)
      )
    )
}

let through = (timeline, target, time, ~previous=?) =>
  timeline->Option.forEach(cues =>
    cues.SessionTimelineCues.through(
      cueSession(target),
      time,
      ~snapshot=?previous->Option.map(cueSession),
    )
  )
let finishCues = (timeline, target) =>
  timeline->Option.forEach(cues => cues.SessionTimelineCues.finish(cueSession(target)))

let advanceEarlier = (previous: t, current: t, sameEncounter, timeline) => {
  // Territory work can outlive an encounter. Explicit reset and source loss clear its ledger.
  let retained = if sameEncounter {
    previous
  } else {
    {
      ...current,
      logRuleTasks: current.logRuleTasks->Array.filter(task => task.rule.scope == "territory"),
    }
  }
  let first = RuleSchedule.nextBefore(retained.logRuleTasks, current.elapsedMs, Task.timing)
  let cues =
    current.pending->Array.filter(alert =>
      alert.outputId->Option.isSome &&
      alert.dueMs < current.elapsedMs &&
      (sameEncounter || alert.scope == Some("territory"))
    )
  let timelinePending =
    timeline->Option.mapOr(false, cues => cues.SessionTimelineCues.firstAtMs < current.elapsedMs)
  if first->Option.isNone && cues->Array.length == 0 && !timelinePending {
    None
  } else {
    // Drain deadlines against the old world and scopes before applying this record.
    let logical = {
      ...previous,
      elapsedMs: current.elapsedMs,
      sequence: current.sequence,
      pending: cues,
      alertChanges: [],
      contentFailures: [],
      ruleTrace: [],
      positionRequests: [],
      logRuleTasks: retained.logRuleTasks->Array.copy,
      logRuleState: retained.logRuleState->Map.entries->Map.fromIterator,
      outputOwners: retained.outputOwners->Map.entries->Map.fromIterator,
    }
    let active = owner => owns(previous, owner) || owns(current, owner)
    let due = ref(first)
    while due.contents->Option.isSome {
      let task = due.contents->Option.getOrThrow
      through(timeline, logical, task.dueMs)
      Outputs.deliverKeyedCues(logical, active, task.dueMs)
      settleScheduled(logical, task)
      due := RuleSchedule.nextBefore(logical.logRuleTasks, current.elapsedMs, Task.timing)
    }
    let before = current.elapsedMs -. 1.0
    through(timeline, logical, before)
    Outputs.deliverKeyedCues(logical, active, before)
    Some(logical)
  }
}

let retainOwned = (entries, owner, active) => {
  let retained = Map.make()
  entries->Map.forEachWithKey((value, key) => {
    if active(owner(value)) {
      retained->Map.set(key, value)
    }
  })
  retained
}
let projectOwned = (current: t, earlier: option<t>, active) => {
  let owned = earlier->Option.getOr(current)
  let outputOwners = retainOwned(owned.outputOwners, output => output.ownerId, active)
  {
    ...current,
    outputOwners,
    alertChanges: earlier->Option.mapOr([], earlier =>
      earlier.alertChanges->Array.filter(change =>
        switch change {
        | Retract(_) => true
        | Upsert({id}) => outputOwners->Map.get(id)->Option.mapOr(false, output => output.active)
        }
      )
    ),
    positionRequests: earlier->Option.mapOr([], source => source.positionRequests),
    contentFailures: current.contentFailures->Array.concat(
      earlier->Option.mapOr([], source => source.contentFailures),
    ),
    ruleTrace: earlier
    ->Option.mapOr([], source => source.ruleTrace)
    ->Array.concat(current.ruleTrace),
    logRuleState: retainOwned(owned.logRuleState, (value: Task.local) => value.ownerId, active),
    logRuleTasks: owned.logRuleTasks->Array.filter(task => active(task.ownerId)),
    pending: current.pending
    ->Array.filter(alert =>
      earlier->Option.isNone || alert.outputId->Option.isNone || alert.dueMs >= current.elapsedMs
    )
    ->Array.concat(earlier->Option.mapOr([], source => source.pending)),
  }
}

let apply = (current: t, previous: t, event, timeline) => {
  let encounter = current.encounter
  if (
    encounter.encounterLogRules->Array.length == 0 &&
    encounter.initialState->Option.isNone &&
    !(encounter.timelineTriggers->Array.some(trigger => trigger.outputId->Option.isSome))
  ) {
    through(timeline, current, current.elapsedMs -. 1.0, ~previous)
    finishCues(timeline, current)
    current.positionRequests->Array.length == 0 ? current : {...current, positionRequests: []}
  } else {
    let scopes = scopeList(current)
    let root = scopes->Array.find(scope => scope.parentId->Option.isNone)
    let rootId = root->Option.map(scope => scope.id)
    let phase =
      rootId->Option.flatMap(id => scopes->Array.find(scope => scope.parentId == Some(id)))
    let owner = mechanicOwner(current, previous, rootId)
    let active = ownerId =>
      Some(ownerId) == owner ||
      Some(ownerId) == territoryOwner(current) ||
      scopes->Array.some(scope => scope.id == ownerId)
    let sameEncounter = owner->Option.isSome && owner == previous.mechanicOwner
    let earlier = advanceEarlier(previous, current, sameEncounter, timeline)
    let target = projectOwned(current, earlier, active)
    target.mechanicOwner = owner
    let prior = earlier->Option.getOr(previous)
    prior.logRuleTasks->Array.forEach(task => {
      if !active(task.ownerId) {
        Effects.trace(target, task, "cancel", "ownerClosed", target.elapsedMs)
      }
    })
    Outputs.retractClosedOutputs(target, previous)
    if sameEncounter {
      let ownerFrame = earlier->Option.getOr(current)
      target.sharedState = ownerFrame.sharedState
    } else {
      target.sharedState = owner->Option.isNone
        ? Some(Callbacks.emptyState)
        : Callbacks.initializeEncounter(target)
      target.rounds = Rounds.clear(target.rounds)
    }
    if target.sharedState->Option.isSome {
      receive(target, owner, phase->Option.map(scope => scope.id))
    }
    finishCues(timeline, target)
    Outputs.deliverKeyedCues(target, active, target.elapsedMs)
    finishInput(target, event)
    target
  }
}
