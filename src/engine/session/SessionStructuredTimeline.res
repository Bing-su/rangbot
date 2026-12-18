open SessionTimelineCues

type structuredUpdate = {session: session, closesAt: closesAt, cues: option<timelineCues>}

let updateStructured = (
  current: session,
  previous: session,
  event: SessionInput.t,
): structuredUpdate =>
  switch previous.structured {
  | None => {session: current, closesAt: _ => Float.Constants.positiveInfinity, cues: None}
  | Some(prior) =>
    let frame = SessionTimelineInput.advance(
      current,
      event,
      previous,
      prior.frame,
      prior.signalKinds,
    )
    let cleared = frame.cleared
    // The first start retains pre-pull observations. A restart closes the old pull.
    let scoped = if cleared && (!frame.running || prior.frame.running) {
      {...current, positionSequenceFloor: event.sequence}
    } else {
      current
    }
    let next = {
      ...prior,
      frame,
      waits: frame.timelineError->Option.isNone ? prior.waits : [],
      cueLastAt: cleared ? None : prior.cueLastAt,
    }
    let {retain, cues, closesAt} = prepare(next)
    {
      session: {
        ...scoped,
        cleared: current.cleared || cleared,
        pending: current.pending->Array.filter(retain),
        structured: Some(next),
      },
      closesAt,
      cues,
    }
  }
