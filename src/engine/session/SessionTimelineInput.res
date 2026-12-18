type session = SessionFrame.t
type input = SessionInput.t

let timelineObservation = (current: session, input: input) =>
  if current.zoneId != Some(current.encounter.zoneId) {
    None
  } else {
    // Wrapped LogLine messages already take the numbered log path.
    switch input.kind {
    | "overlayEvent" => TimelineInput.message(input.message)
    | "log" =>
      input.parsed->Option.flatMap(LogInput.observation)->Option.flatMap(TimelineInput.observation)
    | _ => None
    }
  }

let observations = (current, input, signalKinds) =>
  switch timelineObservation(current, input) {
  | Some(signal) if signalKinds->Set.has(signal.kind) =>
    switch signal.kind {
    | "InCombat" =>
      // First snapshots and restored observations do not establish a transition.
      let transition = WorldState.combatTransition(current.world, current.sequence)
      [TimelineInput.withCombatTransition(signal, transition)]
    | "Ability"
      if current.actionObservation->Option.flatMap(action => action.skipTimelineAbility) ==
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
  let atMs = current.elapsedMs
  let action = SessionLifecycle.timelineAction(
    (current :> SessionLifecycle.state),
    current.sourceChange,
    current.zoneId != previous.SessionFrame.zoneId,
  )
  switch action {
  | ResetOnly => TimelineRuntime.step(frame, TimelineExecution.Reset({atMs, sequence: None}), None)
  | Advance | ResetBeforeSignals =>
    TimelineRuntime.step(
      frame,
      TimelineExecution.Advance({
        atMs,
        sequence: current.sequence,
        signals: observations(current, input, signalKinds),
      }),
      Some({resetBeforeSignals: action == ResetBeforeSignals}),
    )
  }
}
