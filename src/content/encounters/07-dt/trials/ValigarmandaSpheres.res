type lane =
  | @as("northFront") NorthFront
  | @as("northBack") NorthBack
  | @as("middleFront") MiddleFront
  | @as("middleBack") MiddleBack
  | @as("southFront") SouthFront
  | @as("southBack") SouthBack

type lanes<'lane> = array<'lane>

let lanes = [NorthFront, NorthBack, MiddleFront, MiddleBack, SouthFront, SouthBack]
let laneKey = (value: lane) => (value :> string)

let sphereLane = y =>
  // Sphere centers are five yalms apart, with the northernmost at Y=87.5.
  if y < 88.0 {
    NorthFront
  } else if y < 93.0 {
    NorthBack
  } else if y < 98.0 {
    MiddleFront
  } else if y < 103.0 {
    MiddleBack
  } else if y < 108.0 {
    SouthFront
  } else {
    SouthBack
  }

let collectSphereLane = (occupied: lanes<lane>, coordinate: CompassGeometry.logCoordinate) =>
  switch coordinate {
  | CompassGeometry.Blank(_) => occupied
  | CompassGeometry.Measured(y) =>
    let lane = sphereLane(y)
    occupied->Array.includes(lane) ? occupied : occupied->Array.concat([lane])
  }

let safeSphereLane = (occupied: lanes<lane>) =>
  occupied->Array.length == 5 ? lanes->Array.find(lane => !Array.includes(occupied, lane)) : None
