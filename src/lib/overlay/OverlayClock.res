@scope("Math") @val external ceil: float => float = "ceil"
@scope("Math") @val external round: float => float = "round"

let imminentMs = 10_000.0

type countdown = {value: float, decimals: int, delay: float}

let countdownStep = (remaining, imminentPrecision, relative) => {
  if !relative && imminentPrecision && remaining >= imminentMs {
    let value = ceil(remaining /. 1000.0)
    // The precision changes on the next millisecond at exactly ten seconds.
    let delay = remaining == imminentMs ? 1.0 : remaining -. (value -. 1.0) *. 1000.0
    {decimals: 0, value, delay}
  } else {
    let tenths = round(remaining /. 100.0)
    {decimals: 1, value: tenths /. 10.0, delay: max(1.0, remaining -. tenths *. 100.0 +. 51.0)}
  }
}

let nextTimelineFrame = (now, fps, lastDeadline) => {
  let interval = 1000.0 /. fps
  switch lastDeadline {
  // Resume from the current time after dropping a frame or waking an idle surface.
  | None => now +. interval
  | Some(last) if now < last || now >= last +. interval => now +. interval
  | Some(last) => last +. interval
  }
}

let previewDeadline = (now, fps, deadline) =>
  switch deadline {
  // Animation timestamps can land slightly before a fractional frame boundary.
  | Some(next) if now +. 0.5 < next => None
  | Some(next) => Some(nextTimelineFrame(max(now, next), fps, deadline))
  | None => Some(nextTimelineFrame(now, fps, None))
  }

type playback = {sampledAtMs: float, positionMs: float, playing: bool}

@get external playback: OverlayPreview.frame => option<playback> = "playback"
@get external timeOffset: OverlayPreview.frame => option<float> = "timeOffsetMs"

let playbackAdvance = (playback, now) =>
  switch playback {
  | Some({playing: true, sampledAtMs}) => max(0.0, now -. sampledAtMs)
  | _ => 0.0
  }

let playbackOffset = (frame, now) =>
  frame->timeOffset->Option.getOr(0.0) +. playbackAdvance(playback(frame), now)
