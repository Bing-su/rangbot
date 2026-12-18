type tile =
  | @as("northCorner") NorthCorner
  | @as("northwestNorth") NorthwestNorth
  | @as("northeastNorth") NortheastNorth
  | @as("northwestWest") NorthwestWest
  | @as("insideNorth") InsideNorth
  | @as("northeastEast") NortheastEast
  | @as("westCorner") WestCorner
  | @as("insideWest") InsideWest
  | @as("insideEast") InsideEast
  | @as("eastCorner") EastCorner
  | @as("southwestWest") SouthwestWest
  | @as("insideSouth") InsideSouth
  | @as("southeastEast") SoutheastEast
  | @as("southwestSouth") SouthwestSouth
  | @as("southeastSouth") SoutheastSouth
  | @as("southCorner") SouthCorner

type platform =
  | @as("northwest") Northwest
  | @as("northeast") Northeast
  | @as("southwest") Southwest
  | @as("southeast") Southeast

type position = CompassGeometry.point

type optionalPosition = {
  x?: option<CompassGeometry.logCoordinate>,
  y?: option<CompassGeometry.logCoordinate>,
}

let axis = [89.0, 93.0, 96.0, 100.0, 104.0, 107.0, 111.0]
let rows = [
  (89.0, [(100.0, NorthCorner)]),
  (93.0, [(96.0, NorthwestNorth), (104.0, NortheastNorth)]),
  (96.0, [(93.0, NorthwestWest), (100.0, InsideNorth), (107.0, NortheastEast)]),
  (100.0, [(89.0, WestCorner), (96.0, InsideWest), (104.0, InsideEast), (111.0, EastCorner)]),
  (104.0, [(93.0, SouthwestWest), (100.0, InsideSouth), (107.0, SoutheastEast)]),
  (107.0, [(96.0, SouthwestSouth), (104.0, SoutheastSouth)]),
  (111.0, [(100.0, SouthCorner)]),
]
let board = rows->Array.map(((y, row)) => (y, Map.fromArray(row)))->Map.fromArray

let tiles = rows->Array.flatMap(((_, row)) => row->Array.map(((_, tile)) => tile))

let closestAxis = value =>
  axis->Array.reduce(89.0, (closest, coordinate) =>
    CompassGeometry.absolute(coordinate -. value) < CompassGeometry.absolute(closest -. value)
      ? coordinate
      : closest
  )

let swordPosition = ({?x, ?y}: optionalPosition): option<position> =>
  switch (
    x->Option.flatMap(CompassGeometry.measured),
    y->Option.flatMap(CompassGeometry.measured),
  ) {
  | (Some(x), Some(y)) => Some({x, y})
  | _ => None
  }

let boardTile = ({x, y}: CompassGeometry.point) =>
  board->Map.get(closestAxis(y))->Option.flatMap(row => row->Map.get(closestAxis(x)))

let platformAt = ({x, y}: CompassGeometry.point) =>
  if y < 100.0 {
    x < 100.0 ? Northwest : Northeast
  } else if x < 100.0 {
    Southwest
  } else {
    Southeast
  }

let projectToMain = ({x, y}: CompassGeometry.point, platform, offset): CompassGeometry.point =>
  switch platform {
  | Northwest => {x: x +. offset, y: y +. offset}
  | Northeast => {x: x -. offset, y: y +. offset}
  | Southwest => {x: x +. offset, y: y -. offset}
  | Southeast => {x: x -. offset, y: y -. offset}
  }
