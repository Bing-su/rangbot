type timer

@val @scope("performance") external now: unit => float = "now"
@val external setTimeout: (unit => unit, float) => timer = "setTimeout"
@val external clearTimeout: timer => unit = "clearTimeout"

type snapshot = {
  positionMs: float,
  sampledAtMs: float,
  seekRevision: int,
  playing: bool,
  routed: ReplayTimeline.state,
}
type playback = {
  getSnapshot: unit => snapshot,
  subscribe: (unit => unit) => unit => unit,
  seek: float => unit,
  toggle: unit => unit,
  dispose: unit => unit,
}

let createReplayPlayback = (timeline: ReplayTimeline.timeline): playback => {
  let cursor = timeline.createCursor()
  let listeners = Set.make()
  let snapshot = ref({
    positionMs: timeline.firstTimelineMs,
    sampledAtMs: 0.0,
    seekRevision: 0,
    playing: false,
    routed: cursor.seek(timeline.firstTimelineMs),
  })
  let startPosition = ref(0.0)
  let startWall = ref(0.0)
  let timer = ref(None)

  let positionAt = sampledAt =>
    ReplayPlayback.positionAt(startPosition.contents, startWall.contents, sampledAt, timeline.endMs)
  let rec publish = (positionMs, sampledAtMs, playing, seekRevision) => {
    snapshot := {positionMs, sampledAtMs, playing, seekRevision, routed: cursor.seek(positionMs)}

    // A subscriber can seek or dispose synchronously during notification.
    if playing {
      let next = cursor.nextInputMs()->Option.getOr(timeline.endMs)
      timer := Some(setTimeout(advance, ReplayPlayback.delayUntilInput(positionMs, next)))
    }
    listeners->Set.forEach(listener => listener())
  }
  and advance = () => {
    let sampledAt = now()
    let position = positionAt(sampledAt)
    let playing = position < timeline.endMs
    publish(position, sampledAt, playing, snapshot.contents.seekRevision)
  }
  let stopTimer = () => {
    timer.contents->Option.forEach(clearTimeout)
    timer := None
  }
  let seek = position => {
    stopTimer()
    publish(position, now(), false, snapshot.contents.seekRevision + 1)
  }
  let toggle = () => {
    if snapshot.contents.playing {
      stopTimer()
      let sampledAt = now()
      publish(positionAt(sampledAt), sampledAt, false, snapshot.contents.seekRevision)
    } else if timeline.firstTimelineMs < timeline.endMs {
      if snapshot.contents.positionMs == timeline.endMs {
        seek(timeline.firstTimelineMs)
      }
      startPosition := snapshot.contents.positionMs
      startWall := now()
      advance()
    }
  }
  {
    getSnapshot: () => snapshot.contents,
    subscribe: listener => {
      listeners->Set.add(listener)
      () => listeners->Set.delete(listener)->ignore
    },
    seek,
    toggle,
    dispose: stopTimer,
  }
}
