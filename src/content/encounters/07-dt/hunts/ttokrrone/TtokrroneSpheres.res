type quadrant =
  | @as("topLeft") TopLeft
  | @as("topRight") TopRight
  | @as("bottomLeft") BottomLeft
  | @as("bottomRight") BottomRight
type pattern =
  | @as("front") FrontHalf
  | @as("back") BackHalf
  | @as("frontRightBackLeft") FrontRightBackLeft
  | @as("frontLeftBackRight") FrontLeftBackRight
  | @as("unknown") Unknown
type wave = {lastSeenMs: float, count: int, quadrants: array<quadrant>}
type tempestExtra = {
  sourceId: string,
  id: string,
  time: string,
  receivedAtMs: float,
  x: float,
  y: float,
  heading: float,
}
type state = {
  wave: Null.t<wave>,
  patterns: array<pattern>,
  nextPattern: int,
  rotated: bool,
  tempestExtra: Null.t<tempestExtra>,
}

type end = | @as("front") Front | @as("back") Back
type flank = | @as("left") Left | @as("middle") Middle | @as("right") Right
type safeSpot = {end: end, flank: flank}
let arenaCentre: CompassGeometry.point = {x: 53.0, y: -825.0}

let endName = (value: end) => (value :> string)
let flankName = (value: flank) => (value :> string)

// Within each half the source prefers the right flank. Crossed patterns start at the back.
let safeSpots = pattern =>
  switch pattern {
  | FrontHalf => [
      {end: Front, flank: Right},
      {end: Front, flank: Left},
      {end: Front, flank: Middle},
    ]
  | BackHalf => [{end: Back, flank: Right}, {end: Back, flank: Left}, {end: Back, flank: Middle}]
  | FrontRightBackLeft => [{end: Back, flank: Left}, {end: Front, flank: Right}]
  | FrontLeftBackRight => [{end: Back, flank: Right}, {end: Front, flank: Left}]
  | Unknown => []
  }

let initialState = () => {
  wave: Null.null,
  patterns: [],
  nextPattern: 0,
  rotated: false,
  tempestExtra: Null.null,
}

let patternFromQuadrants = quadrants => {
  let topLeft = quadrants->Array.includes(TopLeft)
  let topRight = quadrants->Array.includes(TopRight)
  let bottomLeft = quadrants->Array.includes(BottomLeft)
  let bottomRight = quadrants->Array.includes(BottomRight)
  if topLeft && topRight {
    FrontHalf
  } else if bottomLeft && bottomRight {
    BackHalf
  } else if topLeft && bottomRight {
    FrontRightBackLeft
  } else if topRight && bottomLeft {
    FrontLeftBackRight
  } else {
    Unknown
  }
}

let observeSphere = (state, x, y, nowMs) => {
  let quadrant = switch (y <= arenaCentre.y, x > arenaCentre.x) {
  | (true, true) => TopRight
  | (true, false) => TopLeft
  | (false, true) => BottomRight
  | (false, false) => BottomLeft
  }
  switch state.wave->Null.toOption {
  | Some(prior) if nowMs -. prior.lastSeenMs < 1000.0 =>
    let quadrants =
      prior.quadrants->Array.includes(quadrant)
        ? prior.quadrants
        : prior.quadrants->Array.concat([quadrant])
    let wave = Null.make({count: prior.count + 1, quadrants, lastSeenMs: nowMs})

    // Classify the first six orbs only once the seventh confirms the wave.
    if prior.count == 6 {
      let patterns =
        state.patterns->Array.slice(~end=-1)->Array.concat([patternFromQuadrants(prior.quadrants)])
      {...state, wave, patterns}
    } else {
      {...state, wave}
    }
  | _ => {
      ...state,
      wave: Null.make({count: 1, quadrants: [quadrant], lastSeenMs: nowMs}),
      patterns: state.patterns->Array.concat([Unknown]),
    }
  }
}
