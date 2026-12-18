module Fight = SouthHornState
module Compass = CompassGeometry

let inside = (value: float, lower, upper) => value > lower && value < upper

type puddle = NE | SE | SW | NW | Center

let puddleLocation = ({x, y}: Compass.point) =>
  if inside(x, -338.0, -336.0) {
    Some(Center)
  } else if inside(x, -322.0, -319.0) {
    if inside(y, 140.0, 142.0) {
      Some(NE)
    } else if inside(y, 172.0, 174.0) {
      Some(SE)
    } else {
      None
    }
  } else if inside(x, -354.0, -352.0) {
    if inside(y, 140.0, 142.0) {
      Some(NW)
    } else if inside(y, 172.0, 174.0) {
      Some(SW)
    } else {
      None
    }
  } else {
    None
  }

let wallIcicleSide = ({x, y}: Compass.point): option<Fight.side> =>
  if y == Fight.marbleCenter.y {
    None
  } else if inside(x, -320.0, -318.0) || inside(x, -345.0, -342.0) {
    Some(E)
  } else if inside(x, -356.0, -352.0) || inside(x, -332.0, -330.0) {
    Some(W)
  } else {
    None
  }

let diagonalSide = (point): option<Fight.side> =>
  switch puddleLocation(point) {
  | Some(NE | SW) => Some(W)
  | Some(NW | SE) => Some(E)
  | _ => None
  }

let earlyCrossSide = ({x, y}: Compass.point): option<Fight.side> => {
  let north = inside(y, 140.0, 142.0)
  let south = inside(y, 172.0, 174.0)
  let innerWest = inside(x, -344.0, -342.0)
  let innerEast = inside(x, -332.0, -330.0)
  if (innerEast && south) || (innerWest && north) {
    Some(E)
  } else if (innerWest && south) || (innerEast && north) {
    Some(W)
  } else {
    None
  }
}

let lateCrossAxis = ({x, y}: Compass.point): option<Fight.axis> =>
  if inside(x, -338.0, -336.0) && (inside(y, 134.0, 136.0) || inside(y, 178.0, 180.0)) {
    Some(NorthSouth)
  } else if inside(y, 156.0, 158.0) && (inside(x, -316.0, -314.0) || inside(x, -360.0, -358.0)) {
    Some(EastWest)
  } else {
    None
  }

let consensus = values =>
  switch values->Set.fromArray->Set.values->Array.fromIterator {
  | [value] => Null.make(value)
  | _ => Null.null
  }

type pattern = {side: Null.t<Fight.side>, crossAxis: Null.t<Fight.axis>}

let crossPattern = (points, rain) => {
  let empty = {side: Null.null, crossAxis: Null.null}
  if points->Array.length != (rain == 2 ? 3 : 2) {
    empty
  } else {
    switch rain {
    | 1 | 5 => {...empty, side: points->Array.filterMap(earlyCrossSide)->consensus}
    | 2 => {...empty, side: points->Array.filterMap(diagonalSide)->consensus}
    | _ => {...empty, crossAxis: points->Array.filterMap(lateCrossAxis)->consensus}
    }
  }
}
let rainTwoFirstDodge = (location, cross) =>
  switch location {
  | Some(Center) | None => None
  | Some(puddle) =>
    let crossDodgeEast = puddle == NW || puddle == SE
    Some(cross == crossDodgeEast ? "ESE" : "WSW")
  }

let earlyIcewindClock = (x, facing): option<Fight.clock> =>
  if inside(x, -363.0, -361.0) {
    if facing <= 3 {
      Some(Clockwise)
    } else if facing >= 5 && facing <= 8 {
      Some(Counterclockwise)
    } else {
      None
    }
  } else if inside(x, -313.0, -311.0) {
    if facing >= 8 && facing <= 11 {
      Some(Clockwise)
    } else if facing >= 13 || facing == 0 {
      Some(Counterclockwise)
    } else {
      None
    }
  } else {
    None
  }

let icewindClock = (x, heading, rain): option<Fight.clock> => {
  let facing =
    Fight.directions16->Array.indexOf(Fight.direction16(Compass.headingBearingRadians(heading)))
  if rain == 2 {
    earlyIcewindClock(x, facing)
  } else {
    let west = x < Fight.marbleCenter.x
    let wnw = facing >= 13 && facing <= 15
    let ese = facing >= 5 && facing <= 7
    if x == Fight.marbleCenter.x || (!wnw && !ese) {
      None
    } else {
      Some((west && wnw) || (!west && ese) ? Clockwise : Counterclockwise)
    }
  }
}

let firstTwisterAxis = (clock: Fight.clock): Fight.axis =>
  clock == Clockwise ? NorthSouth : EastWest
let nextTwisterAxis = (clock: Fight.clock): Fight.axis => clock == Clockwise ? EastWest : NorthSouth
