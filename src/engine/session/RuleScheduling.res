module Task = RuleTask
module Schedule = RuleSchedule
module Transition = RuleTransition
module Validate = RuleValidation

type timing = {taskKey: option<string>, dueMs: float}

@val @scope("Object") external freeze: 'value => 'value = "freeze"
@val external numberText: float => string = "String"
@module("es-toolkit") external omit: (Task.t, array<string>) => Task.t = "omit"
external watchClock: Task.watch => Schedule.watch = "%identity"
external taskWatch: Schedule.watch => Task.watch = "%identity"

let duration = (value, context) =>
  switch value {
  | None => 0.0
  | Some(Task.Constant(value)) => value
  | Some(Task.Calculate(calculate)) => calculate(context)
  }

let prepare = (rule: Task.definition, continuation, elapsedMs) => {
  let dueMs = Schedule.deadline(elapsedMs, duration(rule.delayMs, continuation))
  let key = rule.task->Option.flatMap(task => task.key)
  let taskKey = key->Option.flatMap(key => key(continuation))
  switch dueMs {
  | Some(dueMs) if key->Option.isNone || Validate.key(taskKey) => Some({taskKey, dueMs})
  | _ => None
  }
}
let suppressionDeadline = (rule: Task.definition, context, elapsedMs) =>
  Schedule.deadline(elapsedMs, duration(rule.suppressMs, context))

let queryId = (task: Task.t, watch: option<Task.watch>) => {
  // A reply from one attempt cannot satisfy another.
  let prefix = numberText(task.sequence) ++ ":" ++ numberText(task.invocation)
  watch->Option.mapOr(prefix, watch => prefix ++ ":" ++ numberText(watch.attempt))
}

let requestPositions = (task: Task.t, context, elapsedMs, issuedSequence) => {
  let prior = task.watch->Option.map(watchClock)
  let timeout = task.rule.watch->Option.map(watch => watch.timeoutMs)
  switch Schedule.beforeRequest(prior, timeout, task.dueMs, elapsedMs) {
  | InvalidDeadline => Transition.Invalid
  | Expired({atMs}) => Transition.Expire({atMs: atMs})
  | WaitForExpiry({watch}) =>
    let watch = task.watch->Option.getOr(taskWatch(watch))
    Transition.Wait({task: {...task, dueMs: watch.expiresMs, watch}})
  | Request({watch}) =>
    let watch = task.watch->Option.orElse(watch->Option.map(taskWatch))
    let request = task.rule.request->Option.flatMap(request => request(context))
    switch request {
    | None => watch->Option.isNone ? Transition.Ready : Transition.Invalid
    | Some(request) =>
      switch Validate.positionRequest(request) {
      | None => Transition.Invalid
      | Some(request) =>
        switch Schedule.requestDeadline(
          elapsedMs,
          request.timeoutMs,
          watch->Option.map(watchClock),
        ) {
        | None => Transition.Invalid
        | Some(dueMs) =>
          let query: Task.query = {
            id: queryId(task, watch),
            request: freeze(request),
            issuedSequence,
          }
          Transition.Wait({task: {...task, dueMs, ?watch, query}})
        }
      }
    }
  }
}

let continueWatch = (task: Task.t, context: Task.continuation, elapsedMs) =>
  switch (task.watch, task.rule.watch) {
  | (Some(watch), Some(policy)) =>
    let matched = switch context.query {
    | Some({kind: "positions" | "distance"}) => policy.until(context)
    | _ => false
    }
    if Validate.condition(matched)->Option.isNone {
      Transition.Invalid
    } else if matched {
      Transition.Ready
    } else {
      switch Schedule.retryAt(watchClock(watch), task.dueMs, elapsedMs, policy.intervalMs) {
      | None => Transition.Expire({atMs: watch.expiresMs})
      | Some(dueMs) =>
        let nextWatch = switch context.query {
        | None => {...watch, attempt: watch.attempt +. 1.0}
        | Some(query) => {...watch, attempt: watch.attempt +. 1.0, lastQuery: query}
        }
        let next = omit(task, ["query"])
        Transition.Wait({task: {...next, dueMs, watch: nextWatch}})
      }
    }
  | _ => Transition.Ready
  }
