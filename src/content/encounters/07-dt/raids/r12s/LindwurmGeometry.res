module Compass = CompassGeometry
type ordered<'item> = array<'item>
type direction = string
type direction16 = string

let direction8: float => direction = CompassGeometry.direction8
let directions8: array<direction> = CompassGeometry.directions8
let cardinals: array<direction> = CompassGeometry.cardinals
let intercardinals: array<direction> = CompassGeometry.intercardinals
let rotate8: (direction, float) => direction = CompassGeometry.rotate8
let heading16: float => direction16 = CompassGeometry.direction16
let rotate16: (direction16, float) => direction16 = CompassGeometry.rotate16

let center: Compass.point = {x: 100.0, y: 100.0}
let bearing = point => Compass.bearingRadians(center, point)
let actorDirection = (read, id) =>
  ActorPositionEvidence.available(read, id, 30000.0)
  ->Option.flatMap(position => bearing({x: position.x, y: position.y}))
  ->Option.map(direction8)
