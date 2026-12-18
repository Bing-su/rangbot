open SessionTimelineCues

type state = {
  signalKinds: TimelineSubscription.kindSet,
  abilityExecutionFilter: option<TimelineSubscription.abilityExecutionFilter>,
  chatRules: array<TimelineSubscription.chatRule>,
  frame: frame,
  waits: array<wait>,
  cueLastAt: option<history>,
}

type update = {cleared: bool, pending: array<alert>, structured: state}
type positionUpdate = {positionSequenceFloor: float}
@get external structured: session => option<state> = "structured"
@set external settle: (session, state) => unit = "structured"
@get external sessionCleared: session => bool = "cleared"
@get external running: frame => bool = "running"
@get external inputSequence: SessionTimelineInput.input => float = "sequence"
@val @scope("Object")
external apply: (dict<unit>, session, update) => session = "assign"
@val @scope("Object")
external applyPosition: (dict<unit>, session, positionUpdate) => session = "assign"

type structuredUpdate = {session: session, cues: option<timelineCues>}

let updateStructured = (current, previous, event): structuredUpdate =>
  switch structured(previous) {
  | None => {session: current, cues: None}
  | Some(prior) =>
    let frame = SessionTimelineInput.advance(
      current,
      event,
      previous,
      prior.frame,
      prior.signalKinds,
    )
    let cleared = cleared(frame)
    // The first start retains pre-pull observations. A restart closes the old pull.
    let scoped = if cleared && (!running(frame) || running(prior.frame)) {
      applyPosition(Dict.make(), current, {positionSequenceFloor: inputSequence(event)})
    } else {
      current
    }
    let next = {
      ...prior,
      frame,
      waits: frame->error->Option.isNone ? prior.waits : [],
      cueLastAt: cleared ? None : prior.cueLastAt,
    }
    let {retain, cues} = prepare(
      frame,
      next.waits,
      next.cueLastAt,
      {
        bind: SessionCueBinding.bind,
        resolve: SessionCueBinding.resolve,
        completeWait: SessionCueBinding.completeWait,
        settle: (target, waits, cueLastAt) => settle(target, {...next, waits, cueLastAt}),
      },
    )
    {
      session: apply(
        Dict.make(),
        scoped,
        {
          cleared: sessionCleared(current) || cleared,
          pending: current->pending->Array.filter(retain),
          structured: next,
        },
      ),
      cues,
    }
  }
