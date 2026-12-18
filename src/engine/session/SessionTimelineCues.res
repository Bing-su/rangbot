type session
type alert
type boundAlert
type wait = {
  alert: boundAlert,
  elapsedValueKey: string,
  startedMs?: float,
  waitMs: float,
}
type history = Map.t<string, float>
@new external copyHistory: option<history> => history = "Map"
type frame

type trigger
type binding = {alert: boundAlert, trigger: trigger}
type owner = {scopeId: string}
type suppression = {group: string, durationMs: float}

@get external pending: session => array<alert> = "pending"
@get external elapsed: session => float = "elapsedMs"
@get external pendingOwner: alert => option<owner> = "timelineOwner"
@get external boundOwner: boundAlert => owner = "timelineOwner"
@get external dueAt: alert => float = "dueMs"
external asPending: boundAlert => alert = "%identity"
@get external suppression: trigger => option<suppression> = "suppression"
@get external waitFor: trigger => option<float> = "waitMs"
@get external elapsedKey: trigger => option<string> = "elapsedValueKey"
@get external cancelledScopes: frame => array<TimelineState.cancellation> = "cancelledScopes"
@get external scopes: frame => array<TimelineState.scope> = "scopes"
@get external cues: frame => array<TimelineState.cue> = "cues"
@get external cleared: frame => bool = "cleared"
@get external error: frame => option<TimelineState.fault> = "timelineError"
@val @scope("Number") external infinity: float = "POSITIVE_INFINITY"

let retainAlerts = (frame, active, closed, alert) =>
  switch pendingOwner(alert) {
  | None => true
  | Some(_) if frame->error->Option.isSome => false
  | Some(owner) if cleared(frame) => active->Set.has(owner.scopeId)
  | Some(owner) => dueAt(alert) < closed->Map.get(owner.scopeId)->Option.getOr(infinity)
  }

let advanceWaits = (waits, active, target, complete) => {
  let atMs = elapsed(target)
  waits->Array.filterMap((wait: wait) => {
    let owner = boundOwner(wait.alert)
    if !(active->Set.has(owner.scopeId)) {
      None
    } else {
      switch wait.startedMs {
      // The first input that reaches the delay starts the measured wait.
      | None if atMs >= dueAt(asPending(wait.alert)) => Some({...wait, startedMs: atMs})
      | Some(startedMs) if atMs -. startedMs >= wait.waitMs =>
        complete(target, wait, atMs, atMs -. startedMs)
        None
      | _ => Some(wait)
      }
    }
  })
}

let canQueue = (item, active, history, atMs) => {
  let trigger = item.trigger
  let owner = item.alert->boundOwner
  if trigger->waitFor->Option.isSome && !(active->Set.has(owner.scopeId)) {
    false
  } else {
    switch suppression(trigger) {
    | None => true
    | Some(rule) =>
      history
      ->Option.flatMap(history => history->Map.get(rule.group))
      ->Option.mapOr(true, lastAt => atMs -. lastAt >= rule.durationMs)
    }
  }
}

type callbacks = {
  bind: (session, TimelineState.cue) => option<binding>,
  resolve: (session, binding, float, session) => option<boundAlert>,
  completeWait: (session, wait, float, float) => unit,
  settle: (session, array<wait>, option<history>) => unit,
}

type timelineCues = {
  firstAtMs: float,
  through: (session, float, ~snapshot: session=?) => unit,
  finish: session => unit,
}

type delivery = {retain: alert => bool, cues: option<timelineCues>}

let prepareCues = (queue, initialWaits, initialHistory, active, retain, callbacks) => {
  let first = queue->Array.find((cue: TimelineState.cue) => Option.isSome(cue.bindingId))
  if Option.isNone(first) && initialWaits->Array.length == 0 {
    None
  } else {
    let waits = initialWaits->Array.copy
    let updatedHistory = ref(None)
    let index = ref(0)

    let resolve = (target, snapshot, binding, atMs) => {
      switch callbacks.resolve(snapshot, binding, atMs, target) {
      | None => ()
      | Some(alert) =>
        let trigger = binding.trigger
        suppression(trigger)->Option.forEach(rule => {
          let history = switch updatedHistory.contents {
          | Some(history) => history
          | None =>
            let history = copyHistory(initialHistory)
            updatedHistory := Some(history)
            history
          }
          history->Map.set(rule.group, atMs)
        })
        switch (waitFor(trigger), elapsedKey(trigger)) {
        | (Some(waitMs), Some(elapsedValueKey)) =>
          waits->Array.push({alert, elapsedValueKey, waitMs})
        | _ => target->pending->Array.push(asPending(alert))
        }
      }
    }

    // Cues are chronological, including deadlines crossed by sparse input.
    let rec deliverThrough = (target, atMs, snapshot) =>
      switch queue->Array.get(index.contents) {
      | Some(cue) if cue.atMs <= atMs =>
        index := index.contents + 1
        switch callbacks.bind(target, cue) {
        | Some(item)
          if retain(item.alert->asPending) &&
          canQueue(
            item,
            active,
            updatedHistory.contents->Option.orElse(initialHistory),
            cue.atMs,
          ) =>
          resolve(target, snapshot, item, cue.atMs)
        | _ => ()
        }
        deliverThrough(target, atMs, snapshot)
      | _ => ()
      }

    let through = (target, atMs, ~snapshot=?) =>
      deliverThrough(target, atMs, snapshot->Option.getOr(target))
    let finish = target => {
      through(target, elapsed(target))
      let remaining = advanceWaits(waits, active, target, callbacks.completeWait)
      callbacks.settle(target, remaining, updatedHistory.contents->Option.orElse(initialHistory))
    }
    Some({firstAtMs: first->Option.mapOr(infinity, cue => cue.atMs), through, finish})
  }
}

let prepare = (frame: frame, waits, history, callbacks): delivery => {
  let active = frame->scopes->Array.map(scope => scope.id)->Set.fromArray
  let closed = frame->cancelledScopes->Array.map(scope => (scope.id, scope.atMs))->Map.fromArray
  let retain = retainAlerts(frame, active, closed, _)
  {retain, cues: prepareCues(cues(frame), waits, history, active, retain, callbacks)}
}
