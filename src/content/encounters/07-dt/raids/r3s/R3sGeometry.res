module Compass = CompassGeometry
let direction8 = CompassGeometry.direction8
let directions8 = CompassGeometry.directions8
let rotate8 = CompassGeometry.rotate8

type clone = {id: string, cleave: string}
type cloneSpots = {first: array<string>, last: string}
type towerSpots = {firstDir1: string, firstDir2: string, secondDir: string, move: bool}

let pointDirection = point =>
  Compass.bearingRadians({x: 100.0, y: 100.0}, point)->Option.map(direction8)

let actorDirection = (x, y) =>
  switch (Compass.measured(x), Compass.measured(y)) {
  | (Some(x), Some(y)) => pointDirection({x, y})
  | _ => None
  }

let cleaves = (cleave, spot) =>
  [-2.0, -1.0, 0.0, 1.0, 2.0]->Array.some(offset => rotate8(cleave, offset) == spot)

let cloneSafeSpots = (mine: clone, other: clone, mist): option<cloneSpots> => {
  // Our tethered clone's first cleave is safe for us. Its return cleave is dangerous.
  let oppositeMist = mist->Option.map(dir => rotate8(dir, 4.0))
  let first =
    directions8->Array.filter(spot =>
      cleaves(mine.cleave, spot) && !cleaves(other.cleave, spot) && oppositeMist != Some(spot)
    )
  let last =
    directions8->Array.find(spot => !cleaves(mine.cleave, spot) && !cleaves(other.cleave, spot))
  switch last {
  | Some(last) if first->Array.length > 0 => Some({first, last: rotate8(last, 4.0)})
  | _ => None
  }
}

let towerSafeSpots = (boss, abilityId): option<towerSpots> => {
  let firstRight = abilityId == "9AE8" || abilityId == "9AE9"
  let secondRight = abilityId == "9AE8" || abilityId == "9AEB"
  let firstSafe = rotate8(boss, firstRight ? 2.0 : 6.0)
  let earlier = rotate8(firstSafe, -1.0)
  let later = rotate8(firstSafe, 1.0)
  let first =
    directions8->Array.filterWithIndex((spot, index) =>
      mod(index, 2) == 1 && (spot == earlier || spot == later)
    )
  switch first {
  | [firstDir1, firstDir2] =>
    Some({
      firstDir1,
      firstDir2,
      secondDir: rotate8(boss, secondRight ? 6.0 : 2.0),
      move: firstRight == secondRight,
    })
  | _ => None
  }
}
