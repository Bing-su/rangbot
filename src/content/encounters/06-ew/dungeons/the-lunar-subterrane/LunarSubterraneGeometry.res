module Compass = CompassGeometry

type staffSample = {actorId: string, atMs: float, point: Null.t<Compass.point>}
let staffSampleAgeMs = 10000.0

let roundedPosition = (x, y) =>
  switch (Compass.measured(x), Compass.measured(y)) {
  | (Some(x), Some(y)) => Null.make({Compass.x: Math.round(x), y: Math.round(y)})
  | _ => Null.null
  }

let staffSafeSpot = (staff, nowMs) => {
  // Staves cover their row and column. Intersect the rows and columns that remain.
  let safeX = Set.fromArray([-405.0, -397.0])
  let safeY = Set.fromArray([-235.0, -227.0])
  let complete = staff->Array.every(sample =>
    if nowMs -. sample.atMs > staffSampleAgeMs {
      true
    } else {
      switch sample.point->Null.toOption {
      | None => false
      | Some(point) =>
        safeX->Set.delete(point.x)->ignore
        safeY->Set.delete(point.y)->ignore
        true
      }
    }
  )
  if !complete || safeX->Set.size != 1 || safeY->Set.size != 1 {
    "checkStaffLanes"
  } else if safeX->Set.has(-405.0) {
    safeY->Set.has(-235.0) ? "staffNorthwest" : "staffSouthwest"
  } else if safeY->Set.has(-235.0) {
    "staffNortheast"
  } else {
    "staffSoutheast"
  }
}

let verticalFountSafeSpot = coordinates => {
  let ySum = coordinates->Array.reduce(0.0, (sum, point: Compass.point) => sum +. point.y +. 422.0)
  if ySum > 10.0 {
    "global.direction.N"
  } else if ySum < -10.0 {
    "global.direction.S"
  } else if Math.abs(ySum) <= 2.0 {
    "fountMiddle"
  } else {
    "watchOrbs"
  }
}

let fountSafeSpot = points => {
  let coordinates = points->Array.filterMap(Null.toOption)
  let distinct =
    coordinates
    ->Array.map(({x, y}: Compass.point) => Float.toString(x) ++ ":" ++ Float.toString(y))
    ->Set.fromArray
  if distinct->Set.size != 5 {
    "watchOrbs"
  } else {
    let horizontal = coordinates->Array.filter(point => point.y == -422.0)
    let vertical = coordinates->Array.filter(point => point.x == 0.0)
    // The three orbs in a line cross the center. The remaining two split.
    let hLine =
      horizontal->Array.length == 3 &&
        [-13.0, 0.0, 13.0]->Array.every(x => horizontal->Array.some(point => point.x == x))
    let vLine =
      vertical->Array.length == 3 &&
        [-435.0, -422.0, -409.0]->Array.every(y => vertical->Array.some(point => point.y == y))
    switch (hLine, vLine) {
    | (true, false) =>
      let xSum = coordinates->Array.reduce(0.0, (sum, point) => sum +. point.x)
      if xSum > 5.0 {
        "global.direction.W"
      } else if xSum < -5.0 {
        "global.direction.E"
      } else {
        "watchOrbs"
      }
    | (false, true) => verticalFountSafeSpot(coordinates)
    | _ => "watchOrbs"
    }
  }
}
