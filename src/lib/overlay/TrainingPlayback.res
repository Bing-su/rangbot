type mode = Ready | Playing | Paused | Completed

type sample = {
  runId: int,
  elapsedMs: float,
  sampledAtMs: float,
  playing: bool,
}

type state = {scene: SummerfordScenario.scene, mode: mode, sample: sample}

@val @scope("Math")
external round: float => float = "round"

@val @scope("Math")
external floor: float => float = "floor"

let initial = {
  scene: SummerfordScenario.Automatic,
  mode: Ready,
  sample: {runId: 0, elapsedMs: 0.0, sampledAtMs: 0.0, playing: false},
}

let start = (previous, scene, now) => {
  scene,
  mode: Playing,
  sample: {
    runId: previous.sample.runId + 1,
    elapsedMs: SummerfordScenario.checkpoint(scene),
    sampledAtMs: now,
    playing: true,
  },
}

let advance = (state, now) => {
  let elapsedMs =
    state.mode == Playing
      ? min(
          SummerfordScenario.durationMs,
          state.sample.elapsedMs +. round(now -. state.sample.sampledAtMs),
        )
      : state.sample.elapsedMs
  let mode =
    state.mode == Playing && elapsedMs == SummerfordScenario.durationMs ? Completed : state.mode
  {...state, mode, sample: {...state.sample, elapsedMs, sampledAtMs: now, playing: mode == Playing}}
}

let toggle = (state, now) => {
  let state = advance(state, now)
  switch state.mode {
  | Playing => {...state, mode: Paused, sample: {...state.sample, playing: false}}
  | Paused => {...state, mode: Playing, sample: {...state.sample, playing: true}}
  | Ready | Completed => state
  }
}

let stop = state => {...state, mode: Ready, sample: {...state.sample, playing: false}}

let active = state => state.mode != Ready
let needsRestart = state => state.mode == Ready || state.mode == Completed

let modeKey = mode =>
  switch mode {
  | Ready => "training.state.ready"
  | Playing => "training.state.playing"
  | Paused => "training.state.paused"
  | Completed => "training.state.completed"
  }

let stageKey = elapsedMs =>
  if elapsedMs < 3000.0 {
    "training.stage.ready"
  } else if elapsedMs < 10_000.0 {
    "training.stage.opening"
  } else if elapsedMs < 17_000.0 {
    "training.stage.cycle"
  } else {
    "training.stage.finish"
  }

let formatClock = milliseconds => {
  let seconds = floor(milliseconds /. 1000.0)
  let minutes = floor(seconds /. 60.0)
  let pad = value => value->Float.toString->String.padStart(2, "0")
  pad(minutes) ++ ":" ++ pad(seconds -. minutes *. 60.0)
}

let alertRemaining = (elapsedMs, dueMs, durationMs) =>
  durationMs->Option.getOr(4000.0) -. (elapsedMs -. dueMs)
