open TtokrroneSpheres

type range = | @as("in") In | @as("out") Out
type cast = {range: range, flank?: flank}
type relativeSpot = {end: option<end>, flank: flank}
type pose = {point: CompassGeometry.point, heading: float}

type coordinate = CompassGeometry.logCoordinate

type coordinates = {
  x: option<coordinate>,
  y: option<coordinate>,
  heading: option<coordinate>,
}

let directions8 = CompassGeometry.directions8
@val @scope("Math") external absolute: float => float = "abs"
@val @scope("Math") external round: float => float = "round"
let rangeName = (value: range) => (value :> string)

let quarterTurn = CompassGeometry.pi /. 2.0

let validatePose = (x, y, heading) => x == 0.0 && y == 0.0 ? None : Some({point: {x, y}, heading})

let castPose = coordinates =>
  switch (coordinates.x, coordinates.y, coordinates.heading) {
  | (
      Some(CompassGeometry.Measured(x)),
      Some(CompassGeometry.Measured(y)),
      Some(CompassGeometry.Measured(heading)),
    ) =>
    validatePose(x, y, heading)
  | _ => None
  }

let extraPose = (extra: tempestExtra) => validatePose(extra.x, extra.y, extra.heading)

let southFacingSpots = Map.fromArray([
  ("N", {end: Some(Back), flank: Middle}),
  ("NE", {end: Some(Back), flank: Left}),
  ("E", {end: None, flank: Left}),
  ("SE", {end: Some(Front), flank: Left}),
  ("S", {end: Some(Front), flank: Middle}),
  ("SW", {end: Some(Front), flank: Right}),
  ("W", {end: None, flank: Right}),
  ("NW", {end: Some(Back), flank: Right}),
])

let spotInWorld = (spot: safeSpot) => {
  let steps = switch spot.flank {
  | Left => -1.0
  | Middle => 0.0
  | Right => 1.0
  }
  let (base, rotation) = spot.end == Front ? ("S", steps) : ("N", -.steps)
  CompassGeometry.rotateDirection(directions8, base, rotation)
}

let relativeSpots = (spots: array<safeSpot>, pose: option<pose>, rotated): array<relativeSpot> => {
  let unrotated = () => spots->Array.map(spot => {end: Some(spot.end), flank: spot.flank})
  switch pose {
  | None => rotated ? [] : unrotated()
  | Some(pose) =>
    let bearing = CompassGeometry.headingBearingRadians(pose.heading)
    let nearestCardinal = round(bearing /. quarterTurn) *. quarterTurn

    // Orb positions are classified around the centre on cardinal axes.
    if (
      CompassGeometry.distance2d(arenaCentre, pose.point) > 2.0 ||
        absolute(bearing -. nearestCardinal) > 0.05
    ) {
      []
    } else {
      let direction = CompassGeometry.selectDirection(directions8, nearestCardinal)
      let rotation = directions8->Array.indexOf(direction) - directions8->Array.indexOf("S")
      if rotation == 0 {
        unrotated()
      } else {
        let rotation = (0 - rotation)->Int.toFloat
        spots->Array.filterMap(spot => {
          let relative = CompassGeometry.rotateDirection(directions8, spotInWorld(spot), rotation)
          southFacingSpots->Map.get(relative)
        })
      }
    }
  }
}

let preferredSpot = (spots: array<relativeSpot>, flank) => {
  let allowed = switch flank {
  | None => spots
  | Some(flank) => spots->Array.filter(spot => spot.flank == flank)
  }
  allowed->Array.find(spot => spot.end == Some(Back))->Option.orElse(allowed->Array.get(0))
}

let warning = (range, flank, end) => {
  let range = rangeName(range)
  let key = switch (flank, end) {
  | (Some(_), Some(_)) => "tempestCorner"
  | (Some(_), None) => "tempestFlank"
  | (None, Some(_)) => "tempestEnd"
  | (None, None) => "range." ++ range
  }
  let values = dict{"range": range}
  flank->Option.forEach(flank => values->Dict.set("flank", flankName(flank)))
  end->Option.forEach(end => values->Dict.set("end", endName(end)))
  EncounterDefinition.authoredAlert(key, ~options={durationMs: 7000.0, values})
}

let tempestWarning = (cast: cast, spots, pose, rotated) => {
  if spots->Array.length == 0 {
    switch cast.flank {
    | None =>
      EncounterDefinition.authoredAlert(
        "range." ++ rangeName(cast.range),
        ~options={durationMs: 7000.0},
      )
    | Some(flank) => warning(cast.range, Some(flank), None)
    }
  } else {
    let safe = relativeSpots(spots, pose, rotated)
    let best = preferredSpot(safe, cast.flank)
    let splitOutside = switch (best, cast.flank, pose) {
    | (None, Some(flank), Some(_)) =>
      // The split cast leaves the opposite flank safe at the outer range.
      let opposite = flank == Right ? Left : Right
      preferredSpot(safe, Some(opposite))->Option.map(spot =>
        warning(Out, Some(opposite), spot.end)
      )
    | _ => None
    }
    switch splitOutside {
    | Some(alert) => alert
    | None =>
      let centreIsSafe = safe->Array.some(spot => spot.flank == Middle)
      let flank =
        best->Option.flatMap(spot => spot.flank == Middle || centreIsSafe ? None : Some(spot.flank))
      warning(cast.range, cast.flank->Option.orElse(flank), best->Option.flatMap(spot => spot.end))
    }
  }
}
