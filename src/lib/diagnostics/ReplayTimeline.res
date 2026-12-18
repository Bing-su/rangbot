type timelineFrame = {running: bool, awaitingSync: bool}
type structured = {frame: timelineFrame}
type session = {structured: option<structured>}
type active = {session: session}

type state = {sessions: array<active>}

type recording

type step = {state: state}
type inputs = {length: int, step: (state, int) => step}
type checkpoint = {index: int, state: state}

type cursor = {seek: float => state, nextInputMs: unit => option<float>}

type timeline = {startMs: float, endMs: float, firstTimelineMs: float, createCursor: unit => cursor}

type collector = {append: (state, float) => unit, finish: unit => option<timeline>}

@module("../../engine/Replay.res.js") @scope("replay")
external recordedInputs: recording => inputs = "recordedInputs"

@val @scope("Math") external ceil: float => float = "ceil"

let lastInputAt = (times, target) => {
  let first = ref(0)
  let end = ref(times->Array.length)
  while first.contents < end.contents {
    let candidate = (first.contents + end.contents) / 2
    switch times->Array.get(candidate) {
    | Some(at) if at <= target => first := candidate + 1
    | _ => end := candidate
    }
  }
  first.contents - 1
}

let createCursor = (inputs, times, checkpoints, initial, stride): cursor => {
  let current = ref(initial)
  let seek = time => {
    let target = max(0, lastInputAt(times, time))
    // Continue from the cursor unless a retained checkpoint is closer.
    let nearest = checkpoints->Array.get(target / stride)->Option.getOr(initial)
    if target < current.contents.index || nearest.index > current.contents.index {
      current := nearest
    }
    while current.contents.index < target {
      let index = current.contents.index + 1
      current := {index, state: inputs.step(current.contents.state, index).state}
    }
    current.contents.state
  }
  {seek, nextInputMs: () => times->Array.get(current.contents.index + 1)}
}

let firstTimeline = state =>
  state.sessions->Array.some(active =>
    switch active.session.structured {
    | Some({frame}) => frame.running || frame.awaitingSync
    | None => false
    }
  )

let collectReplayTimeline = (recording: recording): collector => {
  let inputs = recordedInputs(recording)
  let times = []
  let checkpoints = []
  // Keep long recordings seekable without retaining routed state for every observation.
  let stride = max(128, Float.toInt(ceil(Int.toFloat(inputs.length) /. 127.0)))
  let firstTimelineMs = ref(None)
  {
    append: (state, time) => {
      let index = times->Array.length
      let at = max(time, times->Array.get(index - 1)->Option.getOr(0.0))
      times->Array.push(at)
      if mod(index, stride) == 0 {
        checkpoints->Array.push({index, state})
      }
      if firstTimelineMs.contents->Option.isNone && firstTimeline(state) {
        firstTimelineMs := Some(at)
      }
    },
    finish: () =>
      switch (
        times->Array.get(0),
        times->Array.get(times->Array.length - 1),
        checkpoints->Array.get(0),
        firstTimelineMs.contents,
      ) {
      | (Some(startMs), Some(endMs), Some(initial), Some(firstTimelineMs)) =>
        Some({
          startMs,
          endMs,
          firstTimelineMs,
          createCursor: () => createCursor(inputs, times, checkpoints, initial, stride),
        })
      | _ => None
      },
  }
}
