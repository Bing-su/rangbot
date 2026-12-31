module Geometry = R12sGeometry

type debuff = | @as("fire") Fire | @as("dark") Dark
type assignment =
  | @as("fire") Fire
  | @as("dark") Dark
  | @as("unmarked") Unmarked
  | @as("unknown") Unknown

type replicationOne = {
  debuffs: dict<debuff>,
  conflicting: bool,
  followup: bool,
  announced: bool,
  finished: bool,
  fireActor: Null.t<ActorView.reference>,
}
let initialReplicationOne = () => {
  debuffs: dict{},
  conflicting: false,
  followup: false,
  announced: false,
  finished: false,
  fireActor: Null.null,
}

let collectDebuff = (state, playerId, debuff) => {
  let previous = state.debuffs->Dict.get(playerId)
  if previous == Some(debuff) {
    state
  } else {
    let debuffs = state.debuffs->Dict.copy
    debuffs->Dict.set(playerId, debuff)
    {...state, debuffs, conflicting: state.conflicting || Option.isSome(previous)}
  }
}

// Six effects establish an unmarked player only when all eight party owners are known.
let replicationAssignment = (state, playerId, party): assignment => {
  switch playerId {
  | None => Unknown
  | Some(_) if state.conflicting => Unknown
  | Some(id) =>
    switch (state.debuffs->Dict.get(id), party) {
    | (Some(Fire), _) => Fire
    | (Some(Dark), _) => Dark
    | (None, Some(party)) if party->Array.length == 8 && party->Array.includes(id) =>
      let effects = state.debuffs->Dict.toArray
      let known = effects->Array.every(((id, _)) => party->Array.includes(id))
      let count = debuff => effects->Array.filter(((_, effect)) => effect == debuff)->Array.length
      known && count(Fire) == 2 && count(Dark) == 4 ? Unmarked : Unknown
    | _ => Unknown
    }
  }
}

type fireLayout = {
  fireIn: Geometry.direction,
  fireOut: Geometry.direction,
  darkIn: Geometry.direction,
  darkOut: Geometry.direction,
}

let fireLayout = (point: CompassGeometry.point): option<fireLayout> =>
  switch Geometry.bearing(point)->Option.map(Geometry.direction8) {
  | Some(direction) if Geometry.intercardinals->Array.includes(direction) =>
    let opposite = Geometry.rotate8(direction, 4.0)
    let inside = point.x > 94.0 && point.x < 106.0
    let fireIn = inside ? direction : opposite
    let fireOut = inside ? opposite : direction
    Some({fireIn, fireOut, darkIn: fireOut, darkOut: fireIn})
  | _ => None
  }
