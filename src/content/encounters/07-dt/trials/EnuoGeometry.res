type direction = string

type rotation = | @as("clockwise") Clockwise | @as("counterclockwise") Counterclockwise

type portal = N | NE | E | SE | S | SW | W | NW | @as("middle") Middle
external portalKey: portal => string = "%identity"
external asPortal: direction => portal = "%identity"
external rotationKey: rotation => string = "%identity"

type gaze = {cone: direction, first: direction, last: direction}

let direction8: float => direction = CompassGeometry.direction8
let rotate8: (direction, float) => direction = CompassGeometry.rotate8
let rotate16: (direction, float) => string = CompassGeometry.rotate16
let directions8: array<direction> = CompassGeometry.directions8

let center: CompassGeometry.point = {x: 100.0, y: 100.0}
let portalDirection = (point: CompassGeometry.point) =>
  if (
    CompassGeometry.absolute(point.x -. center.x) < 1.0 &&
      CompassGeometry.absolute(point.y -. center.y) < 1.0
  ) {
    Middle
  } else {
    CompassGeometry.bearingRadians(center, point)->Option.mapOr(Middle, bearing =>
      asPortal(direction8(bearing))
    )
  }

let gazePath = (heading, rotation) => {
  let cone = direction8(CompassGeometry.headingBearingRadians(heading))
  let step = rotation == Clockwise ? 1.0 : -1.0
  {cone, first: rotate8(cone, -.step), last: rotate8(cone, step *. 2.0)}
}
