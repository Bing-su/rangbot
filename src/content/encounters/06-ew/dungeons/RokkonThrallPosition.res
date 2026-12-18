module Evidence = PositionEvidence
module Compass = CompassGeometry

type heading = Inward | Outward(string)
let direction8 = CompassGeometry.direction8
let rotate8 = CompassGeometry.rotate8

let freshPose: Evidence.options = {maxAgeMs: 1000.0, required: "heading"}
let queryTiming: Evidence.timing = {maxAgeMs: 1000.0, timeoutMs: 500.0}

let requestThrallPositions = (world, actors: Evidence.actorsForPosition) =>
  actors->Array.length == 4
    ? Evidence.missingPositionRequest(world, actors, freshPose, queryTiming)
    : None

let thrallHeading = (center, world, query, reference) =>
  Evidence.sample(world, reference, freshPose, query)->Option.flatMap(pose => {
    let bearing = Compass.bearingRadians(center, {x: pose.x, y: pose.y})
    switch (bearing, pose.heading) {
    | (Some(bearing), Some(heading)) =>
      let position = direction8(bearing)
      let facing = direction8(Compass.headingBearingRadians(heading))
      Some(rotate8(facing, 4.0) == position ? Inward : Outward(position))
    | _ => None
    }
  })

let safeThrallDirection = (center, world, actors: Evidence.actorsForPosition, query) =>
  if actors->Array.length != 4 {
    None
  } else {
    let headings = actors->Array.filterMap(actor => thrallHeading(center, world, query, actor))
    if headings->Array.length != 4 {
      None
    } else {
      let outward = headings->Array.filterMap(heading =>
        switch heading {
        | Outward(position) => Some(position)
        | Inward => None
        }
      )
      // Both formations leave a safe pocket between the two outward-facing thralls.
      switch outward {
      | [first, second] if rotate8(first, 2.0) == second => Some(rotate8(first, 1.0))
      | [first, second] if rotate8(first, -2.0) == second => Some(rotate8(first, -1.0))
      | _ => None
      }
    }
  }
