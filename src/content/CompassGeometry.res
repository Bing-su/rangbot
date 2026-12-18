type point = {x: float, y: float}

// ACT casts can carry a numeric coordinate, a blank field, or no coordinate.
@unboxed type logCoordinate = Measured(float) | Blank(string)

let measured = coordinate =>
  switch coordinate {
  | Some(Measured(value)) => Some(value)
  | _ => None
  }

type directions<'direction> = array<'direction>

@val @scope("Math") external pi: float = "PI"
@val @scope("Math") external atan2: (float, float) => float = "atan2"
@val @scope("Math") external round: float => float = "round"
@val @scope("Math") external floor: float => float = "floor"
@val @scope("Math") external absolute: float => float = "abs"
@val @scope("Math") external hypot: (float, float) => float = "hypot"
@val @scope("Number") external epsilon: float = "EPSILON"

let fullTurn = pi *. 2.0

let modulo = (value, divisor) => {
  let remainder = Float.mod(value, divisor)
  Float.mod(remainder +. divisor, divisor)
}

// North of the origin has bearing zero. Coincident coordinates have no bearing.
let bearingRadians = (origin: point, target: point) =>
  origin.x == target.x && origin.y == target.y
    ? None
    : Some(modulo(atan2(target.x -. origin.x, origin.y -. target.y), fullTurn))

let headingBearingRadians = heading => modulo(pi -. heading, fullTurn)

let directionIndex = (bearing, count) => {
  let index = modulo(bearing, fullTurn) *. count /. fullTurn +. 0.5
  let nearest = round(index)
  // Preserve clockwise ties after floating-point conversion and whole turns.
  let snapped = absolute(index -. nearest) <= epsilon *. count *. 4.0 ? nearest : index
  Float.mod(floor(snapped), count)
}

let directionAtOption = (directions, index) =>
  if index >= 0.0 && index < directions->Array.length->Int.toFloat && floor(index) == index {
    directions->Array.get(Float.toInt(index))
  } else {
    None
  }

let directionAt = (directions, index) => {
  switch directionAtOption(directions, index) {
  | Some(direction) => direction
  | None =>
    JsError.RangeError.throwWithMessage("Direction requires a finite angle or integer rotation")
  }
}

let selectDirection = (directions: directions<'direction>, bearing) => {
  let count = directions->Array.length->Int.toFloat
  directionAt(directions, directionIndex(bearing, count))
}

let rotateDirection = (directions: directions<'direction>, direction, steps) => {
  let from = directions->Array.indexOf(direction)->Int.toFloat
  let count = directions->Array.length->Int.toFloat
  directionAt(directions, modulo(from +. steps, count))
}

let distance2d = (first: point, second: point) => hypot(second.x -. first.x, second.y -. first.y)

type cardinal = string
type compass8 = string
type compass16 = string

type sector = N | NE | E | SE | S | SW | W | NW
let sectors: directions<sector> = [N, NE, E, SE, S, SW, W, NW]
let sectorAt = bearing => selectDirection(sectors, bearing)
let directions8: directions<compass8> = sectors->Array.map(value => (value :> string))
let cardinals: directions<cardinal> = ["N", "E", "S", "W"]
let intercardinals: directions<compass8> = ["NE", "SE", "SW", "NW"]
let directions16: directions<compass16> = [
  "N",
  "NNE",
  "NE",
  "ENE",
  "E",
  "ESE",
  "SE",
  "SSE",
  "S",
  "SSW",
  "SW",
  "WSW",
  "W",
  "WNW",
  "NW",
  "NNW",
]

type coordinatePredicate = option<logCoordinate> => bool
let hasCoordinate: coordinatePredicate = coordinate =>
  switch coordinate {
  | None | Some(Blank("")) => false
  | _ => true
  }

type cardinalPredicate = compass8 => bool
let isCardinal: cardinalPredicate = direction => cardinals->Array.includes(direction)

let direction4 = selectDirection(cardinals, _)
let direction8 = selectDirection(directions8, _)
let direction16 = selectDirection(directions16, _)

// Positive rotation steps turn clockwise, for example north plus two sectors is east.
let rotate8 = (direction, steps) => rotateDirection(directions8, direction, steps)
let rotate16 = (direction, steps) => rotateDirection(directions16, direction, steps)

type directionLabel = compass16 => string
let directionMessageKey: directionLabel = direction => "global.dir" ++ direction
