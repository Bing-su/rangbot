module Compass = CompassGeometry
module Fight = WickedThunderSavageState
module Evidence = PositionEvidence

let direction8 = CompassGeometry.direction8
let intercards = CompassGeometry.intercardinals
let isCardinal = CompassGeometry.isCardinal
let rotate8 = CompassGeometry.rotate8

let center: Compass.point = {x: 100.0, y: 165.0}
let replicaDirection = (point: Evidence.sample) =>
  Compass.bearingRadians(center, {x: point.x, y: point.y})->Option.map(direction8)

type located = {...Fight.cleave, direction: string}

let twilightSafe = (cleaves: array<located>, first) => {
  let wave = cleaves->Array.filter(cleave => cleave.first == first)
  if wave->Array.length != 2 || wave->Array.some(cleave => !isCardinal(cleave.direction)) {
    None
  } else {
    let safe = intercards->Array.filter(candidate =>
      wave->Array.every(cleave => {
        // The replicas face inward. Their left cleave covers the clockwise half.
        let offsets = cleave.side == "left" ? [1.0, 3.0] : [-1.0, -3.0]
        offsets->Array.every(offset => rotate8(cleave.direction, offset) != candidate)
      })
    )
    switch safe {
    | [only] => Some(only)
    | _ => None
    }
  }
}
