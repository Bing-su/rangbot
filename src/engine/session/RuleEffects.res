open SessionFrame
module Task = RuleTask
module Transition = RuleTransition

type prepared = {id: option<string>, alert: option<alert>}
@module("immer") external deepFreeze: ('value, @as(json`true`) _) => 'value = "freeze"
@val @scope("Object")
external issue: (dict<unit>, Task.positionRequest, Task.issueIdentity) => positionRequest = "assign"
external allTasks: Task.cancelTasks => bool = "%identity"
external cancelKeys: Task.cancelTasks => array<string> = "%identity"

// Store only per-frame metadata. Receipt traces need no actor data or capture values.
let trace = (target: t, task: Task.t, stage, reason, atMs) => {
  if target.ruleTrace->Array.length < RuleOutputs.maximumOwnedEntries {
    target.ruleTrace
    ->Array.push({
      ruleId: task.rule.id,
      ownerId: task.ownerId,
      sequence: task.sequence,
      invocation: task.invocation,
      atMs,
      stage,
      reason,
    })
    ->ignore
  }
}

let report = (target: t, rule: Task.definition, reason) => {
  let messageKey = rule.alert->Option.mapOr(Task.triggerId(rule), alert => alert.messageKey)
  target.contentFailures->Array.push({hook: "logRule", messageKey, reason})->ignore
}

let alertOrder = (target: t, task: Task.t): option<authorOrder> =>
  switch (task.rule.order, target.sequence) {
  | (Some(order), Some(sequence)) => Some({sequence, order})
  | _ => None
  }

let prepareAlerts = (target: t, task: Task.t, alerts: array<Task.decisionAlert>) => {
  let order = alertOrder(target, task)
  alerts->Array.map((input): prepared =>
    switch input.expiresAtMs {
    | Some(expiresAtMs) if expiresAtMs <= target.elapsedMs => {id: input.id, alert: None}
    | expires =>
      let options = switch expires {
      | None => input
      | Some(atMs) => {...input, durationMs: atMs -. task.dueMs}
      }
      let alert = SessionInitialize.createAlert(
        task.dueMs,
        input.messageKey,
        (options :> SessionFrame.ruleTemplate),
        input.instruction,
      )
      let alert = {...alert, scope: task.rule.scope}
      let alert = switch input.values {
      | None => alert
      | Some(values) => {...alert, values}
      }
      let alert = switch order {
      | None => alert
      | Some(order) => {...alert, authorOrder: order}
      }
      {id: input.id, alert: Some(alert)}
    }
  )
}

let applyDecision = (target: t, task: Task.t, decision: Task.decision, queue, active) => {
  // Prepare the whole alert batch before committing the queue.
  let alerts = prepareAlerts(target, task, decision.alerts->Option.getOr([]))
  target.logRuleTasks = queue
  if active {
    decision.retract->Option.forEach(ids =>
      ids->Array.forEach(id => RuleOutputs.retract(target, task.ownerId, id))
    )
    decision.cancelTasks->Option.forEach(cancel => {
      let keys = allTasks(cancel) == true ? None : Some(cancelKeys(cancel)->Set.fromArray)
      target.logRuleTasks =
        target.logRuleTasks->Array.filter(pending => {
          let matches =
            keys->Option.mapOr(
              true,
              keys => pending.taskKey->Option.mapOr(false, key => keys->Set.has(key)),
            )
          if (
            pending.stateKey == task.stateKey &&
            Task.triggerId(pending.rule) == Task.triggerId(task.rule) &&
            matches
          ) {
            trace(target, pending, "cancel", "postRun", task.dueMs)
            false
          } else {
            true
          }
        })
    })
  }
  alerts->Array.forEach(({id, alert}) =>
    switch (id, alert) {
    | (Some(id), None) if active => RuleOutputs.retract(target, task.ownerId, id)
    | (None, Some(alert)) => target.pending->Array.push(alert)->ignore
    | (Some(id), Some(alert)) if active => RuleOutputs.upsert(target, task.ownerId, id, alert)
    | _ => ()
    }
  )
}

let issueQuery = (target: t, task: Task.t) =>
  task.query->Option.forEach(query => {
    trace(target, task, "query", "issued", target.elapsedMs)
    let delivery = issue(
      Dict.make(),
      query.request,
      {
        requestId: query.id,
        issuedSequence: query.issuedSequence,
        expiresAtMs: task.dueMs,
      },
    )
    target.positionRequests->Array.push(delivery)->ignore
  })

// Work on a private queue. A bad deadline or a full queue rejects the entire
// decision, including earlier cancellations, memory changes and callouts.
let planTimers = (execution: Task.execution, timers: array<Task.timer>) => {
  let {task, pending} = execution
  let depth = task.timerDepth->Option.getOr(0)
  let queue = ref(pending)
  let canceled = []
  let valid = timers->Array.every(timer => {
    let matches = Task.matchesTimer(task.stateKey, timer.capture, _)
    if timer.action == Cancel || timer.action == Replace {
      queue :=
        queue.contents->Array.filter(other => {
          if matches(other) {
            canceled->Array.push(other)->ignore
            false
          } else {
            true
          }
        })
    }
    if timer.action == Cancel || (timer.action == Keep && queue.contents->Array.some(matches)) {
      true
    } else {
      // Bound a self-rescheduling chain even across a single sparse replay step.
      switch RuleSchedule.deadline(task.dueMs, timer.delayMs) {
      | Some(dueMs) if depth < RuleOutputs.maximumOwnedEntries =>
        let next = {...task, dueMs, capture: deepFreeze(timer.capture), timerDepth: depth + 1}
        switch Transition.enqueue(queue.contents, next, RuleOutputs.maximumOwnedEntries) {
        | Some(tasks) =>
          queue := tasks
          true
        | None => false
        }
      | _ => false
      }
    }
  })
  valid ? Some((queue.contents, canceled)) : None
}

let commit = (target, execution: Task.execution, decision: Task.decision, expiredAtMs) => {
  let {task, base, pending, active} = execution
  let completed = switch expiredAtMs {
  | None => task
  | Some(atMs) =>
    let completed = {...task, dueMs: atMs}
    trace(target, completed, "query", "watchExpired", atMs)
    completed
  }
  let next = Transition.complete(
    base,
    decision.localState->Option.map(deepFreeze),
    decision.state->Option.map(state => Some(deepFreeze(state))),
  )
  applyDecision(target, completed, decision, pending, active)
  trace(
    target,
    completed,
    "resolve",
    decision.diagnostic->Option.getOr("committed"),
    completed.dueMs,
  )
  next
}

let finish = (
  target: t,
  execution: Task.execution,
  outcome: Transition.outcome<Task.t, Task.decision>,
) => {
  let {task, base, pending} = execution
  switch outcome {
  | Inactive => Some(base)
  | QueueFull =>
    report(target, task.rule, "invalidResult")
    None
  | InvalidResult =>
    trace(target, task, "resolve", "invalidResult", task.dueMs)
    report(target, task.rule, "invalidResult")
    None
  | Guarded =>
    trace(target, task, "resolve", "guard", task.dueMs)
    target.logRuleTasks = pending
    Some(base)
  | Pending({task, queue}) =>
    target.logRuleTasks = queue
    issueQuery(target, task)
    Some(base)
  | Commit({decision, expiredAtMs}) =>
    switch decision.timers {
    | Some(timers) if execution.active && timers->Array.length > 0 =>
      switch planTimers(execution, timers) {
      | None =>
        trace(target, task, "resolve", "invalidResult", task.dueMs)
        report(target, task.rule, "invalidResult")
        None
      | Some((pending, canceled)) =>
        let next = commit(target, {...execution, pending}, decision, expiredAtMs)
        canceled->Array.forEach(other => trace(target, other, "cancel", "timer", task.dueMs))
        Some(next)
      }
    | _ => Some(commit(target, execution, decision, expiredAtMs))
    }
  }
}
