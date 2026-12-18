open EncounterDefinition
module Data = EndsingerExtremeState
module Evidence = PositionEvidence
module Compass = CompassGeometry

type coordinates = {
  x?: Compass.logCoordinate,
  y?: Compass.logCoordinate,
  heading?: Compass.logCoordinate,
}
type cast = {...coordinates, abilityId: string, sourceSnapshot: coordinates}
type capture = {actor: Null.t<Evidence.reference>}
type starContext = {
  state: Data.state,
  event: cast,
  world: Evidence.world,
  capture: capture,
  query: option<Evidence.outcome>,
}
type status = {targetId: string}
type statusContext = {state: Data.state, event: status, world: Evidence.world}

let corner = bearing =>
  switch bearing {
  | "NE" => Some(Data.NE)
  | "SE" => Some(Data.SE)
  | "SW" => Some(Data.SW)
  | "NW" => Some(Data.NW)
  | _ => None
  }

let facingCorner = heading => heading->Compass.headingBearingRadians->Compass.direction8->corner
let starPositionFor = (corner: Data.corner): Compass.point =>
  switch corner {
  | NE => {x: 114.0, y: 86.0}
  | SE => {x: 114.0, y: 114.0}
  | SW => {x: 86.0, y: 114.0}
  | NW => {x: 86.0, y: 86.0}
  }

let opposite = (corner: Data.corner): Data.corner =>
  switch corner {
  | NE => SW
  | SE => NW
  | SW => NE
  | NW => SE
  }

let leanAway = (origin: Data.corner, facing: Data.corner) =>
  switch (origin, facing) {
  | (NW, NE) | (NE, NW) => Some("S")
  | (SW, SE) | (SE, SW) => Some("N")
  | (NW, SE) | (SW, NE) | (NE, SE) | (SE, NE) => Some("W")
  | (NW, SW) | (SW, NW) | (NE, SW) | (SE, NW) => Some("E")
  | _ => None
  }

let starPosition = ({?x, ?y, ?heading}: coordinates): option<Compass.point> =>
  switch heading->Compass.measured {
  | Some(heading) if Math.round(heading) != 0.0 =>
    heading->facingCorner->Option.map(starPositionFor)
  | _ =>
    switch (x->Compass.measured, y->Compass.measured) {
    | (Some(x), Some(y)) if x != Data.center || y != Data.center => Some({x, y})
    | _ => None
    }
  }

let starAlert = (id, position, head, durationMs) => {
  let origin = Data.quadrant(position)
  let knockback = id == "6FFB" || id == "7000" || id == "7001"
  let dir = (knockback ? origin : opposite(origin))->Data.cornerKey
  let lean = head->Option.flatMap(facingCorner)->Option.flatMap(leanAway(origin, _))
  switch lean {
  | Some(lean) =>
    let key = knockback ? "knockbackLean" : "aoeLean"
    authoredAlert(key, ~options={durationMs, values: dict{"dir": dir, "lean": lean}})
  | None if knockback =>
    authoredAlert("starKnockback", ~options={durationMs, values: dict{"dir": dir}})
  | None => authoredAlert(Compass.directionMessageKey(dir), ~options={durationMs: durationMs})
  }
}

let coordinates = (event: cast): coordinates => {x: ?event.x, y: ?event.y, heading: ?event.heading}

let rules = [
  bindCountedEffect({
    id: "diairesis-actor",
    eventKind: GainsEffect,
    match: {effectId: One("891"), count: One("187")},
    updateState: ({state, event, world}: statusContext) => {
      ...state,
      diairesisId: world.actor(Some(event.targetId)).id->Null.fromOption,
    },
  }),
  bindPositionCast({
    id: "single-star",
    eventKind: StartsUsing,
    match: {abilityId: Many(["6FFA", "6FFB"])},
    capture: ({state, world}: starContext): capture => {
      actor: world.actor(state.diairesisId->Null.toOption).reference,
    },
    request: ({capture, world}: starContext) =>
      Evidence.missingPositionRequest(world, [capture.actor], Data.recentHeading, Data.queryTiming),
    postRun: ({event, capture, world, query}: starContext) =>
      switch starPosition(coordinates(event)) {
      | None => {diagnostic: InsufficientEvidence}
      | Some(star) =>
        let head =
          Evidence.sample(world, capture.actor, Data.recentHeading, query)->Option.flatMap(sample =>
            sample.heading
          )
        {alerts: [starAlert(event.abilityId, star, head, 6000.0)]}
      },
  }),
  bindAbility({
    id: "star-order",
    eventKind: ActionEffect,
    match: {abilityId: Many(["6FFE", "6FFF", "7000", "7001"])},
    delayMs: Computed(
      ({event}: starContext) =>
        event.abilityId == "6FFF" || event.abilityId == "7001" ? 6500.0 : 0.0,
    ),
    postRun: ({event}: starContext) =>
      switch starPosition(event.sourceSnapshot) {
      | None => {diagnostic: InsufficientEvidence}
      | Some(star) => {alerts: [starAlert(event.abilityId, star, None, 3000.0)]}
      },
  }),
]
