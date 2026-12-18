open EncounterDefinition
module Compass = CompassGeometry
module Query = PositionQueryFields

let center: Compass.point = {x: 100.0, y: 100.0}
let eastWest = ["outsideWest", "insideWest", "insideEast", "outsideEast"]
let northSouth = ["outsideNorth", "insideNorth", "insideSouth", "outsideSouth"]
let lanes = [
  "outsideNorth",
  "insideNorth",
  "outsideEast",
  "insideEast",
  "outsideSouth",
  "insideSouth",
  "outsideWest",
  "insideWest",
]

let ventDirection = (sample: Query.sample) =>
  Compass.bearingRadians(center, {x: sample.x, y: sample.y})->Option.map(Compass.direction8)

let ventCallout = positions =>
  switch positions {
  | [first, second] =>
    switch (ventDirection(first), ventDirection(second)) {
    | (Some(a), Some(b)) if !Compass.isCardinal(a) && !Compass.isCardinal(b) =>
      let firstIndex = Compass.directions8->Array.indexOf(a)
      let secondIndex = Compass.directions8->Array.indexOf(b)
      let low = min(firstIndex, secondIndex)
      let high = max(firstIndex, secondIndex)
      // Adjacent vents share one wall. The opposite wall is safe, including across north.
      switch high - low {
      | 6 => Some(authoredAlert("direction.S"))
      | 2 =>
        let midpoint = (low + high) / 2
        Compass.directions8
        ->Array.get(mod(midpoint + 4, 8))
        ->Option.map(safe => authoredAlert("direction." ++ safe))
      | 4 =>
        let (first, second) = firstIndex < secondIndex ? (a, b) : (b, a)
        let values = dict{
          "first": Compass.rotateDirection(Compass.directions8, first, -2.0),
          "second": Compass.rotateDirection(Compass.directions8, second, -2.0),
        }
        Some(authoredAlert("ventPair", ~options={values: values}))
      | _ => None
      }
    | _ => None
    }
  | _ => None
  }

let torchCallout = (positions: array<Query.sample>) =>
  if positions->Array.length == 0 {
    None
  } else {
    let safe = Set.fromArray(lanes)
    let allKnown = positions->Array.every(({x, y}) => {
      let column = Compass.floor((x -. 85.0) /. 10.0)
      let row = Compass.floor((y -. 85.0) /. 10.0)
      // Check bounds before converting to int, which truncates large values.
      switch (
        eastWest->Compass.directionAtOption(column),
        northSouth->Compass.directionAtOption(row),
      ) {
      | (Some(column), Some(row)) =>
        safe->Set.delete(column)->ignore
        safe->Set.delete(row)->ignore
        true
      | _ => false
      }
    })
    if !allKnown {
      None
    } else {
      switch safe->Set.values->Array.fromIterator {
      | [first] => Some(authoredAlert("lane." ++ first))
      | [first, second] =>
        Some(authoredAlert("torchPair", ~options={values: dict{"first": first, "second": second}}))
      | _ => None
      }
    }
  }
