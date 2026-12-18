open EncounterDefinition

type direction = string
type side = string
type directions<'dir> = array<'dir>
type sequenceTiming = Duration(float) | ExpiresAt(float)
type hunt = {direction: direction, outToIn: bool}

let cleaveSafeDirection = (heading, side: side) => {
  // Round clone cleaves to four facings before rotating to the safe half.
  let facing = CompassGeometry.direction4(CompassGeometry.headingBearingRadians(heading))
  CompassGeometry.rotate8(facing, side == "left" ? 2.0 : -2.0)
}

let diagonals: array<(direction, direction, direction)> = [
  ("N", "E", "NE"),
  ("S", "E", "SE"),
  ("S", "W", "SW"),
  ("N", "W", "NW"),
]

let collapseCleaves = (directions: directions<direction>) =>
  if directions->Array.length <= 1 {
    directions
  } else {
    switch diagonals->Array.find(((first, second, _)) =>
      directions->Array.every(direction => direction == first || direction == second)
    ) {
    | Some((_, _, diagonal)) => [diagonal]
    | None => directions
    }
  }

let sequenceAlert = (directions, timing) => {
  let values =
    directions
    ->Array.mapWithIndex((direction, index) => ("dir" ++ Int.toString(index + 1), direction))
    ->Dict.fromArray
  let options = switch timing {
  | Duration(durationMs) => {severity: Info, values, durationMs}
  | ExpiresAt(expiresAtMs) => {severity: Info, values, expiresAtMs}
  }
  authoredAlert("sequence" ++ Int.toString(directions->Array.length), ~options)
}

let center: CompassGeometry.point = {x: 100.0, y: 100.0}
let witchHunt = (first, second) => {
  let distance = CompassGeometry.distance2d(first, second)
  switch CompassGeometry.bearingRadians(center, first) {
  | Some(bearing) if distance != 0.0 =>
    let outToIn = distance < 15.0
    let clockwise = if CompassGeometry.absolute(first.x -. second.x) < CompassGeometry.epsilon {
      first.x < 100.0 ? first.y < second.y : second.y < first.y
    } else if first.y < 100.0 {
      first.x < second.x
    } else {
      second.x < first.x
    }
    let offset = if clockwise {
      outToIn ? 6.0 : 1.0
    } else if outToIn {
      2.0
    } else {
      7.0
    }
    Some({direction: CompassGeometry.rotate8(CompassGeometry.direction8(bearing), offset), outToIn})
  | _ => None
  }
}
