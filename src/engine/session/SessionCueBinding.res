open SessionTimelineCues

type world = WorldState.t
type queries = WorldState.queries
type sharedState
type resolved
type conditionOutput
type instruction

@unboxed
type value = Text(string) | Numeric(float)
type values = dict<value>
type resolvedAlert = {
  messageKey: string,
  values: option<values>,
  instruction: option<instruction>,
}
type verdict<'result> = {data: option<'result>}
type schema<'raw, 'result>
type conditionContext = {state: option<sharedState>}
type encounter = {timelineTriggers: array<trigger>}
type authorOrder = {sequence: float, order: float}
type timelineOwner = {occurrenceId: string, scopeId: string}
type authorFields = {
  authorOrder: option<authorOrder>,
  timelineOwner: timelineOwner,
  mutable outputId?: string,
}
type deliveryValues = {values: values}

type failureReason = | @as("invalidResult") InvalidResult | @as("exception") Exception
type failureHook = | @as("timelineCondition") Condition | @as("timelineResolve") Resolve
type failure = {hook: failureHook, messageKey: string, reason: failureReason}

@module("./SessionCodecs.res.js") @scope("sessionSchemas")
external conditionSchema: schema<conditionOutput, bool> = "conditionResult"
@module("./SessionCodecs.res.js") @scope("sessionSchemas")
external resolveSchema: schema<resolved, resolvedAlert> = "resolvedAlertSchema"
@send external safeParse: (schema<'raw, 'result>, 'raw) => verdict<'result> = "safeParse"

@get external encounter: session => encounter = "encounter"
@get external sequence: session => option<float> = "sequence"
@get external world: session => world = "world"
@get external positionFloor: session => float = "positionSequenceFloor"
@get external sharedState: session => option<sharedState> = "sharedState"
@get external failures: session => array<failure> = "contentFailures"
@get external delay: trigger => option<float> = "delayMs"
@get external messageKey: trigger => string = "messageKey"
@get external outputId: trigger => option<string> = "outputId"
@get external order: trigger => option<float> = "order"
@get external condition: trigger => option<conditionContext => conditionOutput> = "condition"
@get external resolve: trigger => option<(queries, option<sharedState>) => resolved> = "resolve"
@get external resolveParameters: trigger => option<array<string>> = "resolveParameters"
@get external alertMessage: boundAlert => string = "messageKey"
@get external alertValues: boundAlert => option<values> = "values"
@get external alertInstruction: boundAlert => option<instruction> = "instruction"
@val external numericId: string => int = "Number"
@val @scope("Object") external hasValue: (values, string) => bool = "hasOwn"

@module("./SessionInitialize.res.js") @scope("sessionState")
external createAlert: (float, string, 'template, ~instruction: instruction=?) => alert =
  "createAlert"

@val @scope("Object")
external authorAlert: (dict<unit>, alert, authorFields) => boundAlert = "assign"
@val @scope("Object")
external resolvedValues: (dict<unit>, boundAlert, deliveryValues) => boundAlert = "assign"
@val @scope("Object")
external measuredAlert: (dict<unit>, boundAlert, alert, deliveryValues) => alert = "assign"

let bind = (current, cue: TimelineState.cue) =>
  cue.bindingId->Option.map(id => {
    let trigger = switch encounter(current).timelineTriggers->Array.get(numericId(id)) {
    | Some(trigger) => trigger
    | None => JsError.throwWithMessage("Unknown structured timeline binding")
    }
    let dueMs = switch RuleSchedule.deadline(cue.atMs, trigger->delay->Option.getOr(0.0)) {
    | Some(dueMs) => dueMs
    | None =>
      JsError.RangeError.throwWithMessage("Structured alert time is outside the safe integer range")
    }
    let authorOrder = switch (sequence(current), order(trigger)) {
    | (Some(sequence), Some(order)) => Some({sequence, order})
    | _ => None
    }
    let fields: authorFields = {
      authorOrder,
      timelineOwner: {occurrenceId: cue.occurrenceId, scopeId: cue.scopeId},
    }
    outputId(trigger)->Option.forEach(id => fields.outputId = Some(id))
    let alert = authorAlert(Dict.make(), createAlert(dueMs, messageKey(trigger), trigger), fields)
    {alert, trigger}
  })

let checkedCondition = (snapshot, trigger) =>
  switch condition(trigger) {
  | None => Ok(true)
  | Some(condition) =>
    try {
      let allowed = condition({state: sharedState(snapshot)})
      switch safeParse(conditionSchema, allowed).data {
      | Some(allowed) => Ok(allowed)
      | None => Error(InvalidResult)
      }
    } catch {
    | _ => Error(Exception)
    }
  }

let checkedValues = (result: resolvedAlert, trigger) =>
  switch result.values {
  | Some(values) if result.messageKey == messageKey(trigger) && Option.isNone(result.instruction) =>
    let available =
      resolveParameters(trigger)->Option.mapOr(
        true,
        Array.every(_, key => Some(key) == elapsedKey(trigger) || hasValue(values, key)),
      )
    available ? Ok(values) : Error(InvalidResult)
  | _ => Error(InvalidResult)
  }

let resolvedCue = (snapshot, binding, atMs) =>
  switch resolve(binding.trigger) {
  | None => Ok(binding.alert)
  | Some(resolve) =>
    try {
      let view = WorldState.queries(world(snapshot), atMs, Some(positionFloor(snapshot)))
      let result = resolve(view, sharedState(snapshot))
      switch safeParse(resolveSchema, result).data {
      | None => Error(InvalidResult)
      | Some(result) =>
        checkedValues(result, binding.trigger)->Result.map(values =>
          resolvedValues(Dict.make(), binding.alert, {values: values})
        )
      }
    } catch {
    | _ => Error(Exception)
    }
  }

let resolve = (snapshot, binding, atMs, target) => {
  let messageKey = alertMessage(binding.alert)
  switch checkedCondition(snapshot, binding.trigger) {
  | Error(reason) =>
    target->failures->Array.push({hook: Condition, messageKey, reason})
    None
  | Ok(false) => None
  | Ok(true) =>
    switch resolvedCue(snapshot, binding, atMs) {
    | Ok(alert) => Some(alert)
    | Error(reason) =>
      target->failures->Array.push({hook: Resolve, messageKey, reason})
      None
    }
  }
}

let completeWait = (target, wait: wait, atMs, elapsedMs) => {
  let {alert, elapsedValueKey} = wait
  let values =
    alertValues(alert)
    ->Option.mapOr([], Dict.toArray)
    ->Array.concat([(elapsedValueKey, Numeric(elapsedMs))])
    ->Dict.fromArray
  let delivery = createAlert(
    atMs,
    alertMessage(alert),
    alert,
    ~instruction=?alertInstruction(alert),
  )
  target->pending->Array.push(measuredAlert(Dict.make(), alert, delivery, {values: values}))
}
