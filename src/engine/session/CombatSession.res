open SessionFrame
type state = SessionFrame.t
let create = SessionInitialize.create
let advance = SessionObservation.advance
type contexts = SessionInitialize.contexts
@val @scope("Object") external updateContext: (dict<unit>, state, contexts) => state = "assign"
let authorSequence = alert => alert.authorOrder->Option.mapOr(-1.0, order => order.sequence)
let authorOrder = alert => alert.authorOrder->Option.mapOr(-1.0, order => order.order)
let orderAlerts = (left, right) => {
  let due = left.dueMs -. right.dueMs
  let sequence = authorSequence(left) -. authorSequence(right)
  if !Ordering.isEqual(due) {
    due
  } else if !Ordering.isEqual(sequence) {
    sequence
  } else {
    authorOrder(left) -. authorOrder(right)
  }
}

let deliver = (current: state) => {
  let (alerts, pending) =
    current.pending->Array.partition(alert => alert.dueMs <= current.elapsedMs)
  alerts->Array.sort(orderAlerts)
  {...current, alerts, pending}
}

// Direct input and routed observations run lifecycle, timeline, rules and delivery in the same order.
let advanceEncounter = (current: state, previous, event: SessionInput.t) => {
  let invalidated = current.sourceChange->Option.isSome || current.encounterReset->Option.isSome
  let current = invalidated ? {...current, positionSequenceFloor: event.sequence} : current
  let update = SessionStructuredTimeline.updateStructured(current, previous, event)
  deliver(PlannedRules.apply(update, previous, event))
}

let finish = (observed: state, previous, event: SessionInput.t) => {
  switch SessionActorLifecycle.update(observed) {
  | Observe(observed) => advanceEncounter(observed, previous, event)
  | IgnoreDefeated =>
    // Keep territory-wide execution identity so later target rows cannot replay this action.
    // The encounter clock still advances without a rule or timeline signal.
    let clockOnly = {...observed, logEvent: None, actionObservation: None}
    let result = advanceEncounter(clockOnly, previous, event)
    {...result, logEvent: observed.logEvent}
  }
}

let stepPrepared = (previous, event) =>
  finish(SessionObservation.receive(previous, event), previous, event)
let step = (previous, input) => stepPrepared(previous, SessionObservation.prepare(input))
let stepObserved = (previous, observation, event) =>
  finish(SessionObservation.routed(previous, observation, event), previous, event)
let setContext = (current: state, context) =>
  updateContext(Dict.make(), current, SessionInitialize.contexts(context, current.encounter))

type upcoming = (state, option<float>) => array<TimelineUpcoming.previewRow>
let upcoming: upcoming = (current: state, limit) =>
  current.structured->Option.mapOr([], structured =>
    TimelineRuntime.upcoming(
      structured.frame,
      limit->Option.getOr(9_007_199_254_740_991.0),
    )->Array.map(TimelineUpcoming.upcomingPreview)
  )
let display = (current: state) =>
  current.structured->Option.mapOr([], structured =>
    TimelineDisplay.timelineDisplay(structured.frame)
  )
