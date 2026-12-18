module Geometry = R12sGeometry
type corner = NE | NW
type side = | @as("left") Left | @as("right") Right
type color = | @as("green") Green | @as("purple") Purple
type cleave =
  | @as("front") Front
  | @as("right") Right
  | @as("back") Back
  | @as("left") Left

type orb = {side: side, color: color}
type doorbossState = {
  orbs: dict<orb>,
  purpleSide: Null.t<side>,
  conflictingOrbs: bool,
  act1Corner: Null.t<corner>,
  curtainCorner: Null.t<corner>,
  stackCorner: Null.t<corner>,
  cleave: Null.t<cleave>,
  reach: Null.t<Geometry.direction>,
}
let cornerKey = (value: corner) => (value :> string)
let sideKey = (value: side) => (value :> string)
let cleaveKey = (value: cleave) => (value :> string)

let initialDoorboss = () => {
  orbs: dict{},
  purpleSide: Null.null,
  conflictingOrbs: false,
  act1Corner: Null.null,
  curtainCorner: Null.null,
  stackCorner: Null.null,
  cleave: Null.null,
  reach: Null.null,
}

type stage = ActOne | Curtain | Stack
type blobRegion = {
  stage: stage,
  corner: corner,
  minX: float,
  maxX: float,
  minY: float,
  maxY: float,
}

// The open bounds distinguish consecutive blob patterns.
let blobRegions = [
  {
    stage: ActOne,
    corner: NW,
    minX: 112.0,
    maxX: Float.Constants.positiveInfinity,
    minY: 87.9,
    maxY: 89.7,
  },
  {
    stage: ActOne,
    corner: NE,
    minX: Float.Constants.negativeInfinity,
    maxX: 89.0,
    minY: 87.9,
    maxY: 89.7,
  },
  {
    stage: Curtain,
    corner: NE,
    minX: Float.Constants.negativeInfinity,
    maxX: 92.0,
    minY: 86.5,
    maxY: 87.5,
  },
  {
    stage: Curtain,
    corner: NW,
    minX: 109.0,
    maxX: Float.Constants.positiveInfinity,
    minY: 86.5,
    maxY: 87.5,
  },
  {stage: Stack, corner: NW, minX: 88.75, maxX: 89.75, minY: 96.0, maxY: 97.0},
  {stage: Stack, corner: NE, minX: 110.25, maxX: 111.25, minY: 96.0, maxY: 97.0},
]

let observeBlob = (state, point: CompassGeometry.point) => {
  let region =
    blobRegions->Array.find(bounds =>
      point.x > bounds.minX &&
      point.x < bounds.maxX &&
      point.y > bounds.minY &&
      point.y < bounds.maxY
    )
  switch (
    region,
    state.act1Corner->Null.toOption,
    state.curtainCorner->Null.toOption,
    state.stackCorner->Null.toOption,
  ) {
  | (Some({stage: ActOne, corner}), None, _, None) => {...state, act1Corner: Null.make(corner)}
  | (Some({stage: Curtain, corner}), Some(_), None, None) => {
      ...state,
      curtainCorner: Null.make(corner),
    }
  | (Some({stage: Stack, corner}), Some(_), Some(_), None) => {
      ...state,
      stackCorner: Null.make(corner),
    }
  | _ => state
  }
}

let observeOrb = (state, id, color: color, x) => {
  if x == 100.0 {
    state
  } else {
    let side: side = x < 100.0 ? Left : Right
    switch state.orbs->Dict.get(id) {
    | Some(previous) if previous.color == color && previous.side == side => state
    | Some(_) => {...state, conflictingOrbs: true}
    | None =>
      let orbs = state.orbs->Dict.copy
      orbs->Dict.set(id, {color, side})
      let entries = orbs->Dict.valuesToArray
      let greens = side =>
        entries->Array.filter(orb => orb.color == Green && orb.side == side)->Array.length
      let left = greens(Left)
      let right = greens(Right)
      let purpleSide = if color == Purple {
        Some(side)
      } else if left == 4 {
        Some(Right)
      } else if right == 4 {
        Some(Left)
      } else {
        state.purpleSide->Null.toOption
      }
      let conflicting =
        entries->Array.some(orb => orb.color == Purple && Some(orb.side) != purpleSide) ||
        left >= 4 && purpleSide == Some(Left) ||
        (right >= 4 && purpleSide == Some(Right))
      {
        ...state,
        orbs,
        purpleSide: purpleSide->Null.fromOption,
        conflictingOrbs: state.conflictingOrbs || conflicting,
      }
    }
  }
}

let actOneSafeSpots = (state, tank): array<Geometry.direction> =>
  switch state.act1Corner->Null.toOption {
  | None => []
  | Some(corner) =>
    let side = corner == NW ? "E" : "W"
    let corner = cornerKey(corner)
    switch state.reach->Null.toOption {
    | None => [corner, side]
    | Some(reach) =>
      let party = reach == side ? side : corner
      [tank ? party == side ? corner : side : party]
    }
  }

let curtainSafeSpot = (corner: Null.t<corner>, point: CompassGeometry.point): option<
  Geometry.direction,
> =>
  switch corner->Null.toOption {
  | None => None
  | Some(corner) if point.y <= 100.0 => Some(cornerKey(corner))
  | Some(NE) => Some(point.x < 100.0 ? "SW" : "NE")
  | Some(NW) => Some(point.x < 100.0 ? "NW" : "SE")
  }
