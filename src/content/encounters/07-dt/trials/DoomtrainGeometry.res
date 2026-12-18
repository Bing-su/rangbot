type trainDirection = string
let direction16: float => trainDirection = CompassGeometry.direction16

type cardinal = N | E | S | W
type hailMoves = | @as(2) Two | @as(3) Three | @as(4) Four
type motion = {angle: float, radiansPerMs: float}
type centers<'coordinate> = array<'coordinate>
let cardinalKey = (value: cardinal) => (value :> string)

let cardinalDirections = [N, E, S, W]
let hailMoveAbilities = ("B258", "B259", "B25A")
let (twoMoves, threeMoves, fourMoves) = hailMoveAbilities
let hailAbilityIds = [twoMoves, threeMoves, fourMoves]

let hailDuration = moves =>
  switch moves {
  | Two => 7500.0
  | Three => 10500.0
  | Four => 13500.0
  }

let countHailMoves = abilityId =>
  switch abilityId {
  | id if id == twoMoves => Two
  | id if id == threeMoves => Three
  | _ => Four
  }

let hailCarCenter = (point: CompassGeometry.point, carCenters: centers<float>, knownCenter) =>
  // The cars are thirty yalms long and their centers are fifty yalms apart.
  carCenters
  ->Array.find(y => CompassGeometry.absolute(point.y -. y) <= 15.0)
  ->Option.orElse(knownCenter)

let hailLanding = (previous, moves, centerY, point: CompassGeometry.point) => {
  let previousIndex = cardinalDirections->Array.indexOf(previous)
  switch moves {
  | Four => Some(previous)
  | Two => cardinalDirections->Array.get(mod(previousIndex + 2, 4))
  | Three =>
    let pi = CompassGeometry.pi
    centerY
    ->Option.flatMap(center => CompassGeometry.bearingRadians({x: 100.0, y: center}, point))
    ->Option.flatMap(observed => {
      let oldBearing = Int.toFloat(previousIndex) *. pi /. 2.0
      let delta = Float.mod(3.0 *. pi +. oldBearing -. observed, 2.0 *. pi) -. pi
      cardinalDirections->Array.get(mod(previousIndex + (delta > 0.0 ? 1 : 3), 4))
    })
  }
}

let trainCleaveDirection = (point: CompassGeometry.point, elapsedMs, motion) =>
  CompassGeometry.bearingRadians({x: -400.0, y: -400.0}, point)->Option.map(bearing =>
    direction16(bearing +. motion.angle +. motion.radiansPerMs *. elapsedMs)
  )
