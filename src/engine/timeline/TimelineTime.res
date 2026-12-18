let millisecondsPerSecond = 1000.0
let maximumSeconds = 10_000_000_000.0
let defaultWindowMs = 2500.0

let ticksPerSecond = 10.0
@val @scope("Math") external round: float => float = "round"
@val @scope("Math") external absolute: float => float = "abs"

let isAuthoredTime = seconds => {
  let ticks = seconds *. ticksPerSecond
  absolute(ticks -. round(ticks)) <= 1e-7
}

let toMilliseconds = seconds =>
  round(seconds *. ticksPerSecond) *. (millisecondsPerSecond /. ticksPerSecond)

type offsets = {beforeMs: float, afterMs: option<float>}

let windowOffsets = (role, beforeMs, afterMs) =>
  if role == "until" {
    {beforeMs: beforeMs->Option.getOr(0.0), afterMs}
  } else {
    {
      beforeMs: beforeMs->Option.getOr(defaultWindowMs),
      afterMs: Some(afterMs->Option.getOr(defaultWindowMs)),
    }
  }

type timing = {atMs: option<float>, beforeMs: float, afterMs?: float}

type bounds = {startMs: float, endMs: float}

@val @scope("Number") external infinity: float = "POSITIVE_INFINITY"

let windowBoundsAt = (timing, anchor) =>
  switch anchor {
  | None => {startMs: -.infinity, endMs: infinity}
  | Some(atMs) => {
      startMs: atMs -. timing.beforeMs,
      endMs: atMs +. timing.afterMs->Option.getOr(infinity),
    }
  }

let windowBounds = timing => windowBoundsAt(timing, timing.atMs)

let inWindow = (timing, localMs) => {
  let {startMs, endMs} = windowBounds(timing)
  localMs >= startMs && localMs < endMs
}

let authoredMilliseconds = {
  open ZodSchema
  finiteNumber()
  ->finite
  ->nonnegativeFloat
  ->maxFloat(maximumSeconds)
  ->refineMessage(isAuthoredTime, "Time must use 0.1-second units, for example 42.5")
  ->transform(toMilliseconds)
}
let milliseconds = {
  open ZodSchema
  finiteNumber()->integral->nonnegativeFloat->maxFloat(maximumSeconds *. millisecondsPerSecond)
}
