type session = SessionFrame.t
type alert = SessionFrame.alert
type wait = SessionFrame.wait
type history = SessionFrame.history
type frame = TimelineState.frame
@new external copyHistory: option<history> => history = "Map"
let boundOwner = (alert: alert) =>
  alert.timelineOwner->Option.getOrThrow(~message="Timeline cue has no owner")

let retainAlerts = (frame, active, closesAt, alert) =>
  switch alert.SessionFrame.timelineOwner {
  | None => true
  | Some(_) if frame.TimelineState.timelineError->Option.isSome => false
  | Some(owner) if frame.cleared => active->Set.has(owner.scopeId)
  | Some(owner) => alert.dueMs < closesAt(owner.scopeId)
  }

let advanceWaits = (waits, active, target) => {
  let atMs = target.SessionFrame.elapsedMs
  waits->Array.filterMap((wait: wait) => {
    let owner = boundOwner(wait.alert)
    if !(active->Set.has(owner.scopeId)) {
      None
    } else {
      switch wait.startedMs {
      // The first input that reaches the delay starts the measured wait.
      | None if atMs >= wait.alert.dueMs => Some({...wait, startedMs: atMs})
      | Some(startedMs) if atMs -. startedMs >= wait.waitMs =>
        SessionCueBinding.completeWait(target, wait, atMs, atMs -. startedMs)
        None
      | _ => Some(wait)
      }
    }
  })
}

let canQueue = (item: SessionCueBinding.binding, active, history, atMs) => {
  let trigger = item.trigger
  let owner = item.alert->boundOwner
  if trigger.waitMs->Option.isSome && !(active->Set.has(owner.scopeId)) {
    false
  } else {
    switch trigger.suppression {
    | None => true
    | Some(rule) =>
      history
      ->Option.flatMap(history => history->Map.get(rule.group))
      ->Option.mapOr(true, lastAt => atMs -. lastAt >= rule.durationMs)
    }
  }
}

type timelineCues = {
  firstAtMs: float,
  through: (session, float, ~snapshot: session=?) => unit,
  finish: session => unit,
}

type closesAt = string => float
type delivery = {closesAt: closesAt, retain: alert => bool, cues: option<timelineCues>}

let prepareCues = (timeline: SessionFrame.structured, active, retain) => {
  let {frame: {cues: queue}, waits: initialWaits, cueLastAt: initialHistory} = timeline
  let first = queue->Array.find((cue: TimelineState.cue) => Option.isSome(cue.bindingId))
  if Option.isNone(first) && initialWaits->Array.length == 0 {
    None
  } else {
    let waits = initialWaits->Array.copy
    let updatedHistory = ref(None)
    let index = ref(0)

    let resolve = (target, snapshot, binding, atMs) => {
      switch SessionCueBinding.resolve(snapshot, binding, atMs, target) {
      | None => ()
      | Some(alert) =>
        let trigger = binding.trigger
        trigger.suppression->Option.forEach(rule => {
          let history = switch updatedHistory.contents {
          | Some(history) => history
          | None =>
            let history = copyHistory(initialHistory)
            updatedHistory := Some(history)
            history
          }
          history->Map.set(rule.group, atMs)
        })
        switch (trigger.waitMs, trigger.elapsedValueKey) {
        | (Some(waitMs), Some(elapsedValueKey)) =>
          waits->Array.push({SessionFrame.alert, elapsedValueKey, waitMs})
        | _ => target.SessionFrame.pending->Array.push(alert)
        }
      }
    }

    // Cues are chronological, including deadlines crossed by sparse input.
    let rec deliverThrough = (target, atMs, snapshot) =>
      switch queue->Array.get(index.contents) {
      | Some(cue) if cue.atMs <= atMs =>
        index := index.contents + 1
        switch SessionCueBinding.bind(target, cue) {
        | Some(item)
          if retain(item.alert) &&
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
      through(target, target.SessionFrame.elapsedMs)
      let remaining = advanceWaits(waits, active, target)
      let cueLastAt = updatedHistory.contents->Option.orElse(initialHistory)
      target.structured = Some({...timeline, waits: remaining, cueLastAt})
    }
    Some({
      firstAtMs: first->Option.mapOr(Float.Constants.positiveInfinity, cue => cue.atMs),
      through,
      finish,
    })
  }
}

let prepare = (timeline: SessionFrame.structured): delivery => {
  let frame = timeline.frame
  let active = frame.scopes->Array.map(scope => scope.id)->Set.fromArray
  let closed = frame.cancelledScopes->Array.map(scope => (scope.id, scope.atMs))->Map.fromArray
  let closesAt = id => closed->Map.get(id)->Option.getOr(Float.Constants.positiveInfinity)
  let retain = retainAlerts(frame, active, closesAt, _)
  {closesAt, retain, cues: prepareCues(timeline, active, retain)}
}
