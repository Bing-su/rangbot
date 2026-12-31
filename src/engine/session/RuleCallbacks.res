open SessionFrame
module Task = RuleTask
module Transition = RuleTransition
module Validate = RuleValidation

type emission = {
  clock: Task.clock<unknown>,
  outputId: option<string>,
  values: option<Task.values>,
}
type expiry = {nowMs: float, world: Task.worldQueries, lastQuery: option<Task.positionOutcome>}

type admission = {
  localState: Task.memory,
  sharedState: option<Task.state>,
  dueMs: float,
  taskKey: option<string>,
  capture: Task.state,
  suppressUntilMs: float,
}
type admissionResult = Invalid | Deferred | Collected(Task.memory) | Admitted(admission)

@val @scope("Object") external freeze: 'value => 'value = "freeze"
@val @scope("Object") external hasOwn: ('object, string) => bool = "hasOwn"
@module("immer") external deepFreeze: ('value, @as(json`true`) _) => 'value = "freeze"
@val @scope("Object")
external forPostRun: (dict<unit>, Task.continuation, emission) => Task.postRunContext = "assign"
@val @scope("Object")
external forExpiry: (dict<unit>, Task.continuation, expiry) => Task.expiryContext = "assign"
@module("es-toolkit")
external omitQuery: (Task.continuation, array<string>) => Task.continuation = "omit"
external noDecision: dict<unit> => Task.decision = "%identity"

external asMemory: Task.state => Task.memory = "%identity"
let emptyState: Task.state = freeze(Dict.make())
let emptyValues: Task.values = freeze(Dict.make())
let readMemory = (rule: Task.definition, input) => {
  rule.localContract.read(input)->Option.map(deepFreeze)
}
let readState = input => input->Validate.state->Option.map(deepFreeze)

let continuation = (context: Task.admissionContext, capture, query) => {
  let context: Task.continuation = {
    context: context.context,
    nowMs: context.nowMs,
    world: context.world,
    event: context.event,
    localState: context.localState,
    state: context.state,
    capture,
  }
  switch query {
  | None => context
  | Some(query) => {...context, query}
  }
}
let schedule = (
  rule: Task.definition,
  context: Task.admissionContext,
  target: t,
  suppressUntilMs,
  capture,
) => {
  let current = continuation(context, capture, None)->freeze
  RuleScheduling.prepare(rule, current, target.elapsedMs)->Option.map(schedule => {
    localState: context.localState,
    sharedState: context.state->Option.orElse(target.sharedState),
    dueMs: schedule.dueMs,
    taskKey: schedule.taskKey,
    capture,
    suppressUntilMs,
  })
}

let prepareAdmission = (
  rule: Task.definition,
  context: Task.admissionContext,
  target: t,
  suppressUntilMs,
) => {
  let local = switch rule.preRun {
  | None => Some(context.localState)
  | Some(preRun) => readMemory(rule, preRun(context))
  }
  local->Option.flatMap(localState => {
    let context = freeze({...context, localState})
    let updated = switch rule.updateState {
    | None => target.sharedState
    | Some(update) => readState(update(context))
    }
    updated->Option.flatMap(sharedState => {
      let updated = freeze({
        ...context,
        state: rule.scope == "territory" ? None : Some(sharedState),
      })
      let capture = switch rule.capture {
      | None => Some(emptyState)
      | Some(capture) => readState(capture(updated))
      }
      capture->Option.flatMap(capture => schedule(rule, updated, target, suppressUntilMs, capture))
    })
  })
}

let admitReaction = (rule: Task.definition, context, target: t) =>
  switch RuleScheduling.suppressionDeadline(rule, context, target.elapsedMs) {
  | None => Invalid
  | Some(until) =>
    switch rule.route {
    | None =>
      prepareAdmission(rule, context, target, until)->Option.mapOr(Invalid, value => Admitted(
        value,
      ))
    | Some(route) =>
      switch route(context) {
      | None => Deferred
      | Some(message) =>
        readState(message)
        ->Option.flatMap(capture => schedule(rule, context, target, until, capture))
        ->Option.mapOr(Invalid, value => Admitted(value))
      }
    }
  }

let admit = (
  ~factory,
  rule: Task.definition,
  observations: Task.observations,
  previous: option<Task.local>,
  target: t,
) =>
  switch target.sharedState {
  | None => Deferred
  | Some(_)
    if rule.collect->Option.isNone &&
      previous->Option.mapOr(false, previous =>
        Task.suppressed(previous, rule, target.elapsedMs)
      ) =>
    Deferred
  | Some(sharedState) =>
    let initial = switch (previous, factory) {
    | (Some(previous), _) => Some(previous.localState)
    | (None, Some(initial)) => readMemory(rule, initial())
    | _ => Some(asMemory(emptyState))
    }
    switch initial {
    | None => Invalid
    | Some(localState) =>
      let context: Task.admissionContext = {
        context: observations.context,
        nowMs: observations.nowMs,
        world: observations.world,
        event: observations.event,
        localState,
        state: rule.scope == "territory" ? None : Some(sharedState),
      }
      let context = freeze(context)
      let common = rule.groupCondition->Option.mapOr(true, condition => condition(context))
      let admitted = common && rule.condition->Option.mapOr(true, condition => condition(context))
      if Validate.condition(common)->Option.isNone || Validate.condition(admitted)->Option.isNone {
        Invalid
      } else if !admitted {
        Deferred
      } else {
        switch rule.collect {
        | Some(collect) =>
          readMemory(rule, collect(context))->Option.mapOr(Invalid, values => Collected(values))
        | None => admitReaction(rule, context, target)
        }
      }
    }
  }

let validOutputs = (snapshot: t, task: Task.t, transition: Task.decision, outputId) => {
  let ids = outputId->Option.mapOr(Set.make(), id => Set.fromArray([id]))
  let messages = snapshot.encounter.messageContract
  let alertsValid = transition.alerts->Option.mapOr(true, alerts =>
    alerts->Array.every(alert => {
      let hasParameters = key =>
        hasOwn(messages, key) &&
        !(
          messages
          ->Dict.get(key)
          ->Option.mapOr(
            false,
            keys =>
              keys->Array.some(
                parameter =>
                  !(alert.Task.values->Option.mapOr(false, values => hasOwn(values, parameter))),
              ),
          )
        )
      let duplicate = alert.id->Option.mapOr(false, id => ids->Set.has(id))
      let valid =
        !duplicate &&
        hasParameters(alert.messageKey) &&
        alert.speechKey->Option.mapOr(true, hasParameters)
      if valid {
        alert.id->Option.forEach(id => ids->Set.add(id)->ignore)
      }
      valid
    })
  )
  if (
    !alertsValid ||
    transition.retract->Option.mapOr(false, keys => keys->Array.some(id => ids->Set.has(id)))
  ) {
    false
  } else {
    let newIds = ref(0)
    ids->Set.forEach(id => {
      if !(snapshot.outputOwners->Map.has(RuleOutputs.outputKey(task.ownerId, id))) {
        newIds := newIds.contents + 1
      }
    })
    newIds.contents == 0 ||
      snapshot.outputOwners->Map.size + newIds.contents <= RuleOutputs.maximumOwnedEntries
  }
}

// A timer re-enters the original decision with a new capture. Hooks that
// would run twice or replace that capture cannot share this delivery path.
let acceptsTimers = (rule: Task.definition, decision: Task.decision) =>
  rule.postRun->Option.isSome &&
  rule.task->Option.isNone &&
  rule.delayMs->Option.isNone &&
  rule.request->Option.isNone &&
  rule.capture->Option.isNone &&
  rule.guard->Option.isNone &&
  rule.alert->Option.isNone &&
  decision.cancelTasks->Option.isNone

let parseTransition = (task: Task.t, snapshot: t, result, outputId) =>
  switch Validate.decision(task.rule, result->Option.getOr(noDecision(Dict.make()))) {
  | Some(transition)
    if !(
      transition.state->Option.isSome &&
        (task.rule.scope == "territory" || snapshot.encounter.initialState->Option.isNone)
    ) &&
    (transition.timers->Option.isNone || acceptsTimers(task.rule, transition)) &&
    validOutputs(snapshot, task, transition, outputId) =>
    Some(transition)
  | _ => None
  }

let prepareDecision = (task: Task.t, context: Task.continuation, snapshot, pending) => {
  let rule = task.rule
  let values = rule.resolve->Option.mapOr(emptyValues, resolve => resolve(context))->Validate.values
  let outputId = rule.outputId->Option.flatMap(outputId => outputId(context))
  switch values {
  | Some(values)
    if (rule.outputId->Option.isNone || Validate.key(outputId)) &&
      !(
        rule.resolveParameters->Option.mapOr(false, keys =>
          keys->Array.some(key => !hasOwn(values, key))
        )
      ) =>
    let result = rule.postRun->Option.flatMap(postRun =>
      postRun(
        freeze(
          forPostRun(
            Dict.make(),
            context,
            {
              clock: freeze(Task.clock(task, pending)),
              outputId,
              values: rule.resolve->Option.isSome ? Some(freeze(values)) : None,
            },
          ),
        ),
      )
    )
    parseTransition(task, snapshot, result, outputId)->Option.map(transition => {
      rule.alert->Option.forEach(alert => {
        let bound =
          rule.resolve->Option.isSome
            ? {...alert, id: ?outputId, values}
            : {...alert, id: ?outputId}
        transition.alerts = Some([bound]->Array.concat(transition.alerts->Option.getOr([])))
      })
      transition
    })
  | _ => None
  }
}

let evaluate = (snapshot: t, execution: Task.execution, query) => {
  let {task, base, pending, active} = execution
  let {rule} = task
  switch base.sharedState {
  | None => Transition.Guarded
  | Some(sharedState) =>
    let observations: Task.admissionContext = {
      context: snapshot.triggerContext,
      event: task.event,
      nowMs: task.dueMs,
      localState: base.localState,
      state: rule.scope == "territory" ? None : Some(sharedState),
      world: WorldState.queries(snapshot.world, task.dueMs, Some(snapshot.positionSequenceFloor)),
    }
    let context = continuation(observations, task.capture, query)->freeze
    let callbacks: Transition.callbacks<Task.t, Task.decision> = {
      guard: () =>
        switch rule.guard {
        | None => Some(true)
        | Some(guard) => Validate.condition(guard(context))
        },
      proceed: () =>
        switch query {
        | None =>
          RuleScheduling.requestPositions(
            task,
            context,
            snapshot.elapsedMs,
            snapshot.sequence->Option.getOr(task.sequence),
          )
        | Some(_) => RuleScheduling.continueWatch(task, context, snapshot.elapsedMs)
        },
      decide: () => prepareDecision(task, context, snapshot, pending),
      expire: expiredAtMs => {
        let result =
          rule.watch
          ->Option.flatMap(watch => watch.onExpire)
          ->Option.flatMap(expire =>
            expire(
              freeze(
                forExpiry(
                  Dict.make(),
                  omitQuery(context, ["query"]),
                  {
                    nowMs: expiredAtMs,
                    world: WorldState.queries(
                      snapshot.world,
                      expiredAtMs,
                      Some(snapshot.positionSequenceFloor),
                    ),
                    lastQuery: query->Option.orElse(
                      task.watch->Option.flatMap(watch => watch.lastQuery),
                    ),
                  },
                ),
              ),
            )
          )
        parseTransition(task, snapshot, result, None)
      },
    }
    Transition.execute(callbacks, pending, active, RuleOutputs.maximumOwnedEntries)
  }
}

let initializeEncounter = (target: t) =>
  switch target.encounter.initialState {
  | None => Some(emptyState)
  | Some(initialize) =>
    let result = try {
      switch readState(initialize()) {
      | Some(state) => Ok(state)
      | None => Error("invalidResult")
      }
    } catch {
    | _ => Error("exception")
    }
    switch result {
    | Ok(state) => Some(state)
    | Error(reason) =>
      target.contentFailures
      ->Array.push({hook: "initialState", messageKey: "initialState", reason})
      ->ignore

      // The timeline can still run when the initial encounter snapshot is invalid.
      None
    }
  }
