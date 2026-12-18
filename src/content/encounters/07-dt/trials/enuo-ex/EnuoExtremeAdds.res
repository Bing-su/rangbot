open EncounterDefinition
module Data = EnuoExtremeState
module Compass = CompassGeometry
module Geometry = EnuoGeometry

type config = {state: Data.state, world: Data.world, context: Data.configured}
type source = {source: string}
type sourceContext = {event: source, world: Data.world}

let directions16 = CompassGeometry.directions16
let direction16 = CompassGeometry.direction16

let info = {severity: Info}
let center = Geometry.center

let assignment = ({state, world, context}: config): decision<Data.state> => {
  let next = {...state, towers: [], cones: []}
  let cone = state.cones->Array.some(world.player.matches)
  if !cone && (world.player.id->Option.isNone || state.cones->Array.length != 4) {
    {state: next, diagnostic: InsufficientEvidence}
  } else {
    let strategy = context.options.addPhaseStrat
    if strategy == "none" || state.towers->Array.length != 4 {
      let key = cone ? "coneOnYou" : "soakTower"
      {state: next, alerts: [authoredAlert(key, ~options=info)]}
    } else {
      let sectors =
        Geometry.directions8->Array.filter(sector => state.towers->Array.includes(sector) != cone)
      let index = Data.strategyNumber(strategy) -. 1.0
      let sector = if index >= 0.0 && index < 4.0 {
        sectors->Array.get(Float.toInt(index))
      } else {
        None
      }
      switch sector {
      | None => {state: next, diagnostic: InsufficientEvidence}
      | Some(sector) =>
        let key = cone ? "aimConeAt" : "soakTowerAt"
        let direction = Geometry.rotate16(sector, 1.0)
        {
          state: next,
          alerts: [authoredAlert(key, ~options={...info, values: dict{"direction": direction}})],
        }
      }
    }
  }
}

let recordTowers = ({state, event}: Data.extraContext) => {
  let bearing = Compass.bearingRadians(center, {x: event.x, y: event.y})
  let sector =
    bearing
    ->Option.map(direction16)
    ->Option.map(direction => directions16->Array.indexOf(direction))
    ->Option.flatMap(index => index < 0 ? None : Geometry.directions8->Array.get(index / 2))
  switch sector {
  | Some(sector) if !(state.towers->Array.includes(sector)) => {
      ...state,
      towers: state.towers->Array.concat([sector]),
    }
  | _ => state
  }
}

let recordCone = ({state, event}: Data.markerContext) =>
  state.cones->Array.includes(event.targetId)
    ? state
    : {...state, cones: state.cones->Array.concat([event.targetId])}

let isTank = ({world}: sourceContext) => world.player.isRole("tank")
let interruptShadow = ({event}: sourceContext): decision<Data.state> => {
  alerts: [authoredAlert("interruptShadow", ~options={values: dict{"name": event.source}})],
}

let rules = [
  onCast("looming-emptiness", {abilityId: One("C33E"), source: "Looming Shadow"}, knockback()),
  bindCastExtra({
    id: "tower-positions",
    eventKind: StartsUsingExtra,
    match: {id: One("C35D")},
    updateState: recordTowers,
  }),
  bindMarker({
    id: "cone-targets",
    eventKind: HeadMarker,
    match: {markerId: One("02D1")},
    updateState: recordCone,
  }),
  bindAbility({
    id: "voidal-turbulence",
    eventKind: StartsUsing,
    match: {abilityId: One("C374"), source: "Looming Shadow"},
    delayMs: Fixed(100.0),
    postRun: assignment,
  }),
  bindAbility({
    id: "curse-of-the-flesh",
    eventKind: ActionEffect,
    match: {abilityId: One("C369"), source: "Soothing Shadow"},
    condition: isTarget,
    alert: authoredAlert("cleanseDebuff", ~options={severity: Info}),
  }),
  bindAbility({
    id: "drain-touch",
    eventKind: StartsUsing,
    match: {abilityId: One("C362"), source: "Protective Shadow"},
    condition: isTank,
    suppressMs: Fixed(1000.0),
    postRun: interruptShadow,
  }),
  bindAbility({
    id: "weight-of-nothing",
    eventKind: StartsUsing,
    match: {abilityId: One("C365"), source: "Protective Shadow"},
    condition: isTarget,
    response: tankCleave(),
  }),
  bindAbility({
    id: "demon-eye",
    eventKind: StartsUsing,
    match: {abilityId: One("C366"), source: "Aggressive Shadow"},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("lookMiddle", ~options={severity: Info}),
  }),
]
