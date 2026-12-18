type session = SessionFrame.t
type trigger = SessionFrame.cueTrigger
type binding = {alert: SessionFrame.alert, trigger: trigger}

type failureReason = | @as("invalidResult") InvalidResult | @as("exception") Exception
@val external numericId: string => int = "Number"
@val @scope("Object") external hasValue: (RuleTask.values, string) => bool = "hasOwn"

let bind = (current: session, cue: TimelineState.cue) =>
  cue.bindingId->Option.map(id => {
    let trigger = switch current.encounter.timelineTriggers->Array.get(numericId(id)) {
    | Some(trigger) => trigger
    | None => JsError.throwWithMessage("Unknown structured timeline binding")
    }
    let dueMs = switch RuleSchedule.deadline(cue.atMs, trigger.delayMs->Option.getOr(0.0)) {
    | Some(dueMs) => dueMs
    | None =>
      JsError.RangeError.throwWithMessage("Structured alert time is outside the safe integer range")
    }
    let authorOrder = switch (current.sequence, trigger.order) {
    | (Some(sequence), Some(order)) => Some({SessionFrame.sequence, order})
    | _ => None
    }
    let template = (trigger :> SessionFrame.ruleTemplate)
    let base = SessionInitialize.createAlert(dueMs, trigger.messageKey, template, None)
    let alert = {
      ...base,
      ?authorOrder,
      timelineOwner: {occurrenceId: cue.occurrenceId, scopeId: cue.scopeId},
      outputId: ?trigger.outputId,
    }
    {alert, trigger}
  })

let checkedCondition = (snapshot: session, trigger: trigger) =>
  switch trigger.condition {
  | None => Ok(true)
  | Some(condition) =>
    try {
      let allowed = condition({state: snapshot.sharedState})
      switch ZodSchema.safeParse(SessionCodecs.sessionSchemas.conditionResult, allowed).data {
      | Some(allowed) => Ok(allowed)
      | None => Error(InvalidResult)
      }
    } catch {
    | _ => Error(Exception)
    }
  }

let checkedValues = (result: SessionCodecs.resolvedAlert, trigger: trigger) =>
  switch result.values {
  | Some(values) if result.messageKey == trigger.messageKey && Option.isNone(result.instruction) =>
    let available =
      trigger.resolveParameters->Option.mapOr(
        true,
        Array.every(_, key => Some(key) == trigger.elapsedValueKey || hasValue(values, key)),
      )
    available ? Ok(values) : Error(InvalidResult)
  | _ => Error(InvalidResult)
  }

let resolvedCue = (snapshot: session, binding, atMs) =>
  switch binding.trigger.resolve {
  | None => Ok(binding.alert)
  | Some(resolve) =>
    try {
      let view = WorldState.queries(snapshot.world, atMs, Some(snapshot.positionSequenceFloor))
      let result = resolve(view, snapshot.sharedState)
      switch ZodSchema.safeParse(SessionCodecs.resolvedAlert, result).data {
      | None => Error(InvalidResult)
      | Some(result) =>
        checkedValues(result, binding.trigger)->Result.map(values => {...binding.alert, values})
      }
    } catch {
    | _ => Error(Exception)
    }
  }

let resolve = (snapshot, binding, atMs, target) => {
  let messageKey = binding.alert.messageKey
  switch checkedCondition(snapshot, binding.trigger) {
  | Error(reason) =>
    target.SessionFrame.contentFailures->Array.push({
      hook: "timelineCondition",
      messageKey,
      reason: (reason :> string),
    })
    None
  | Ok(false) => None
  | Ok(true) =>
    switch resolvedCue(snapshot, binding, atMs) {
    | Ok(alert) => Some(alert)
    | Error(reason) =>
      target.SessionFrame.contentFailures->Array.push({
        hook: "timelineResolve",
        messageKey,
        reason: (reason :> string),
      })
      None
    }
  }
}

let completeWait = (target, wait: SessionFrame.wait, atMs, elapsedMs) => {
  let {alert, elapsedValueKey} = wait
  let values =
    alert.values
    ->Option.mapOr([], Dict.toArray)
    ->Array.concat([(elapsedValueKey, RuleTask.Number(elapsedMs))])
    ->Dict.fromArray
  SessionInitialize.checkAlertDeadlines(atMs, (alert :> SessionFrame.ruleTemplate))
  target.SessionFrame.pending->Array.push({...alert, dueMs: atMs, values})
}
