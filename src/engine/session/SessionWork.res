open SessionFrame
module Task = RuleTask
module Rounds = MechanicRounds
module Outputs = RuleOutputs
module Transition = RuleTransition
module Callbacks = RuleCallbacks
module Effects = RuleEffects
module Validate = RuleValidation

@val @scope("Object") external freeze: 'value => 'value = "freeze"
@module("immer") external deepFreeze: ('value, @as(json`true`) _) => 'value = "freeze"
@val @scope("JSON") external encode: array<unknown> => string = "stringify"
external jsonString: string => unknown = "%identity"
external jsonMaybeString: option<string> => unknown = "%identity"
external jsonSequence: option<float> => unknown = "%identity"

let inZone = (target: t) => target.zoneId == Some(target.encounter.zoneId)
let territoryOwner = target =>
  inZone(target) && target.sourceChange != Some(SessionLifecycle.PlayerInvalidated)
    ? Some("territory")
    : None
let scopeList = (target: t) =>
  target.structured->Option.mapOr([], timeline => timeline.frame.scopes)
let owns = (target, ownerId) =>
  target.mechanicOwner == Some(ownerId) ||
  territoryOwner(target) == Some(ownerId) ||
  scopeList(target)->Array.some(scope => scope.id == ownerId)

let executeTask = (target, execution, query) =>
  Effects.finish(target, execution, Callbacks.evaluate(target, execution, query))

let settle = (target: t, task: Task.t, outcome) =>
  switch target.logRuleState->InstanceStore.get(task.stateKey) {
  | Some(prior) if prior.ownerId == task.ownerId =>
    let active = owns(target, task.ownerId)
    try {
      let query =
        task.query->Option.map(_ => outcome->Option.getOr(PositionQueryFields.Timeout({})))
      query->Option.forEach(outcome =>
        Effects.trace(target, task, "query", PositionQueryFields.kind(outcome), task.dueMs)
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
            target.logRuleState = InstanceStore.set(
              target.logRuleState,
              task.stateKey,
              {...prior, localState: next.localState},
            )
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
    | Some(matcher) if RuleMatcher.matches(event, matcher) =>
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

let commitTask = (target: t, replacements, task: Task.t, base) =>
  switch Transition.plan(
    target.logRuleTasks,
    task,
    Task.slot,
    task.dueMs == target.elapsedMs,
    Outputs.maximumOwnedEntries,
  ) {
  | KeepExisting(previous) =>
    // A later rule on this input may cancel the old deadline. Keep the first
    // new admission available until we know whether that happens.
    if (
      task.sequence != previous.sequence &&
      cancellation(previous)->Option.flatMap(cancel => cancel.triggerId)->Option.isSome &&
      !(replacements->Map.has(previous))
    ) {
      replacements->Map.set(previous, task)
    }
    Some(base)
  | AtCapacity =>
    Effects.report(target, task.rule, "invalidResult")
    None
  | Schedule({pending}) =>
    target.logRuleTasks = pending
    Some(base)
  | RunNow({pending}) =>
    executeTask(target, {task, base, pending, active: owns(target, task.ownerId)}, None)
  }

let commitRoundTask = (target: t, replacements, task: Task.t, base) =>
  switch (task.rule.task->Option.flatMap(rule => rule.oncePerRound), task.roundGroup) {
  | (Some(true), Some(group)) =>
    let key = encode([
      jsonString(task.stateKey),
      jsonString(Task.triggerId(task.rule)),
      jsonMaybeString(task.taskKey),
    ])
    switch Rounds.reserve(target.rounds, group, key) {
    | Unavailable => None
    | AlreadyScheduled => Some(base)
    | Reserved({rounds}) =>
      let committed = commitTask(target, replacements, task, base)
      if committed->Option.isSome {
        target.rounds = rounds
      }
      committed
    }
  | _ => commitTask(target, replacements, task, base)
  }

let settleScheduled = (target: t, task) => {
  if target.logRuleTasks->Array.includes(task) {
    target.logRuleTasks = target.logRuleTasks->Array.filter(pending => pending !== task)
    settle(target, task, None)
  }
}

let acceptBoundaries = (target: t, replacements, rule) => {
  let id = Task.triggerId(rule)
  SessionRoundWork.acceptBoundary(target, id)->Array.forEach(task =>
    Effects.trace(target, task, "cancel", "roundClosed", target.elapsedMs)
  )
  if target.cancellationTriggers->Set.has(id) {
    let immediate = []
    target.logRuleTasks =
      target.logRuleTasks->Array.filterMap(task => {
        let ids = cancellation(task)->Option.flatMap(cancel => cancel.triggerId)

        // Same-input admissions belong to the new invocation.
        if (
          Some(task.sequence) == target.sequence ||
            !(ids->Option.mapOr(false, ids => ids->Array.includes(id)))
        ) {
          Some(task)
        } else {
          Effects.trace(target, task, "cancel", "trigger", target.elapsedMs)
          let replacement: option<Task.t> = replacements->Map.get(task)
          switch replacement {
          | Some(next) if next.dueMs == target.elapsedMs => immediate->Array.push(next)->ignore
          | _ => ()
          }
          replacement
        }
      })
    // Publish the queue before an immediate callback can cancel or enqueue work.
    immediate->Array.sort((left, right) =>
      RuleSchedule.compare(Task.timing(left), Task.timing(right))
    )
    immediate->Array.forEach(settleScheduled(target, _))
  }
}

let execution = (target: t) =>
  target.actionObservation->Option.flatMap(observed => observed.execution)
let mechanicOwner = (current: t, previous: t, rootId) =>
  switch SessionLifecycle.ownerAction({
    inZone: inZone(current),
    sourceChange: current.sourceChange,
    encounterReset: current.encounterReset,
    hasRootScope: rootId->Option.isSome,
    timelineCleared: current.structured->Option.map(timeline => timeline.frame.cleared),
    previousOwner: previous.mechanicOwner,
  }) {
  | Release => None
  | Keep => previous.mechanicOwner
  | Start => Some(encode([jsonString("encounter"), jsonSequence(current.sequence)]))
  | CheckLog =>
    let execution = execution(current)->Option.map(RuleMatcher.executionEvent)
    current.logEvent->Option.flatMap(event => {
      let starts =
        current.logRuleState.plan->Array.some(handler =>
          handler.scope == Encounter &&
            MechanicPlan.match(handler.observation, event, execution)->Option.isSome
        )
      starts ? Some(encode([jsonString("encounter"), jsonSequence(current.sequence)])) : None
    })
  }

let observe = (target: t, dispatch) =>
  switch target.logEvent {
  | Some(logEvent)
    if inZone(target) && target.sourceChange != Some(SessionLifecycle.PlayerInvalidated) =>
    let row = logEvent->LogFields.contentEvent->deepFreeze
    let execution =
      execution(target)->Option.map(event =>
        event->LogFields.contentEvent->RuleMatcher.executionEvent->deepFreeze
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
    let replacements = Map.make()
    dispatch(row, execution, world, replacements)
  | _ => ()
  }

let receiveQuery = (target: t, event: SessionInput.t) => {
  let id = event.requestId->Option.getOrThrow
  let result =
    target.logRuleTasks->Array.find(task =>
      task.query->Option.mapOr(false, query => query.id == id)
    )
  switch result {
  | None => ()
  | Some(task) =>
    switch task.query {
    | Some(query) if event.sequence > query.issuedSequence =>
      let outcome = PositionQuery.validatePositionResult(
        query.request,
        event.result->Option.getOrThrow,
        target.elapsedMs,
      )
      switch outcome {
      | Stale(_) if query.request.targetName->Option.isNone =>
        Effects.trace(target, task, "query", "stale", target.elapsedMs)
      | _ =>
        target.logRuleTasks = target.logRuleTasks->Array.filter(other => other !== task)
        // Replies use their receipt time as the continuation clock.
        settle(target, {...task, dueMs: target.elapsedMs}, Some(deepFreeze(outcome)))
      }
    | _ => ()
    }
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
    cues.SessionTimelineCues.through(target, time, ~snapshot=?previous)
  )
let finishCues = (timeline, target) =>
  timeline->Option.forEach(cues => cues.SessionTimelineCues.finish(target))

let advanceEarlier = (
  previous: t,
  update: SessionStructuredTimeline.structuredUpdate,
  sameEncounter,
  sameTerritory,
) => {
  let {session: current, cues: timeline, closesAt} = update
  // A wipe can keep territory work, while a repeated entry can keep the KDL clock.
  let retained = sameEncounter ? previous : current
  let tasks = if sameEncounter && sameTerritory {
    retained.logRuleTasks
  } else {
    retained.logRuleTasks->Array.filter(task =>
      task.rule.scope == "territory" ? sameTerritory : sameEncounter
    )
  }
  // A sparse input may cross several scheduled steps. Check retries too.
  let eligible = (task: Task.t) => task.dueMs < closesAt(task.ownerId)
  let nextDue = tasks => RuleSchedule.nextBefore(tasks, current.elapsedMs, Task.timing, eligible)
  let first = nextDue(tasks)
  let cues =
    current.pending->Array.filter(alert =>
      alert.outputId->Option.isSome &&
      alert.dueMs < current.elapsedMs && (
        alert.scope == Some("territory") ? sameTerritory : sameEncounter
      )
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
      logRuleTasks: tasks->Array.copy,
      logRuleState: retained.logRuleState,
      outputOwners: retained.outputOwners->Map.entries->Map.fromIterator,
    }
    let active = owner => owns(previous, owner) || owns(current, owner)
    let due = ref(first)
    while due.contents->Option.isSome {
      let task = due.contents->Option.getOrThrow
      through(timeline, logical, task.dueMs)
      Outputs.deliverKeyedCues(logical, active, task.dueMs)
      settleScheduled(logical, task)
      due := nextDue(logical.logRuleTasks)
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
    logRuleState: InstanceStore.retain(owned.logRuleState, value => active(value.ownerId)),
    logRuleTasks: owned.logRuleTasks->Array.filter(task => active(task.ownerId)),
    pending: current.pending
    ->Array.filter(alert =>
      earlier->Option.isNone || alert.outputId->Option.isNone || alert.dueMs >= current.elapsedMs
    )
    ->Array.concat(earlier->Option.mapOr([], source => source.pending)),
  }
}
