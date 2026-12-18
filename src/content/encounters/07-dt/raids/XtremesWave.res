type cardinal = N | E | S | W

type avoidance =
  | @as("N") North
  | @as("E") East
  | @as("S") South
  | @as("W") West
  | @as("middle") Middle
let avoidanceKey = (value: avoidance) => (value :> string)

let directions = [N, E, S, W]

let cardinalKey = cardinal =>
  switch cardinal {
  | N => "N"
  | E => "E"
  | S => "S"
  | W => "W"
  }

let waveDirection = (x, y) =>
  if x == 100.0 && y == 100.0 {
    None
  } else {
    // Use the encounter's four-sector rounding to preserve intercardinal ties.
    let index = Float.mod(
      CompassGeometry.round(
        2.0 -. 2.0 *. CompassGeometry.atan2(x -. 100.0, y -. 100.0) /. CompassGeometry.pi,
      ),
      4.0,
    )
    CompassGeometry.directionAtOption(directions, index)
  }

let swellAvoid = (wave, x, y) =>
  switch wave {
  | E | W => y < 95.0 ? North : y > 105.0 ? South : Middle
  | N | S => x < 95.0 ? West : x > 105.0 ? East : Middle
  }
