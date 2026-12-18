type session = SessionTimelineCues.session
type frame = SessionTimelineCues.frame
type input

type encounter = {zoneId: option<string>}
type world = WorldState.t
type overlayMessage = TimelineInput.overlayMessage
type logEvent = TimelineInput.logEvent
type parsedLog = {kind: string, event: logEvent}
type actionObservation = {skipTimelineAbility: option<bool>}

@get external zoneId: session => option<string> = "zoneId"
@get external encounter: session => encounter = "encounter"
@get external world: session => world = "world"
@get external elapsedMs: session => float = "elapsedMs"
@get external sequence: session => option<float> = "sequence"
@get external sourceChange: session => option<SessionLifecycle.sourceChange> = "sourceChange"
@get external actionObservation: session => option<actionObservation> = "actionObservation"
external lifecycle: session => SessionLifecycle.state = "%identity"
@get external inputKind: input => string = "kind"
@get external message: input => option<overlayMessage> = "message"
@get external parsed: input => parsedLog = "parsed"

@module("../timeline/TimelineRuntime.res.js") @scope("timelineRuntime")
external step: (
  frame,
  TimelineExecution.input,
  ~options: TimelineExecution.stepOptions=?,
) => frame = "step"

let timelineObservation = (current, input) =>
  if zoneId(current) != encounter(current).zoneId {
    None
  } else {
    // Wrapped LogLine messages already take the numbered log path.
    switch inputKind(input) {
    | "overlayEvent" => input->message->TimelineInput.message
    | "log" =>
      let log = parsed(input)
      log.kind == "event" ? TimelineInput.observation(log.event) : None
    | _ => None
    }
  }

let observations = (current, input, signalKinds) =>
  switch timelineObservation(current, input) {
  | Some(signal) if signalKinds->Set.has(signal.kind) =>
    switch signal.kind {
    | "InCombat" =>
      // First snapshots and restored observations do not establish a transition.
      let transition = WorldState.combatTransition(world(current), sequence(current))
      [TimelineInput.withCombatTransition(signal, transition)]
    | "Ability"
      if actionObservation(current)->Option.flatMap(action => action.skipTimelineAbility) ==
        Some(true) => []
    | _ => [signal]
    }
  | _ => []
  }

let advance = (
  current: session,
  input,
  previous,
  frame,
  signalKinds: TimelineSubscription.kindSet,
) => {
  let atMs = elapsedMs(current)
  let action = SessionLifecycle.timelineAction(
    lifecycle(current),
    sourceChange(current),
    zoneId(current) != zoneId(previous),
  )
  switch action {
  | ResetOnly => step(frame, Reset({atMs, sequence: None}))
  | Advance | ResetBeforeSignals =>
    step(
      frame,
      Advance({
        atMs,
        sequence: sequence(current),
        signals: observations(current, input, signalKinds),
      }),
      ~options={resetBeforeSignals: action == ResetBeforeSignals},
    )
  }
}
