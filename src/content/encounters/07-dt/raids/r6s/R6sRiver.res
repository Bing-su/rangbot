open EncounterDefinition
module Fight = R6sState
module Compass = CompassGeometry
type state = Fight.state
type context = Fight.context
type motionEvent = {id: string, x: float, y: float}
type motion = {event: motionEvent, state: state}
type turn = {cw: string, ccw: string}

let direction8 = CompassGeometry.direction8
let northwest = ["49", "4A", "4B", "4C", "4D", "4E", "4F", "50"]
let northeast = ["51", "52", "53", "54", "55", "56", "57", "58"]
let south = ["59", "5A", "5B", "5C", "5D", "5E", "5F", "60"]
let locations = northwest->Array.concat(northeast)->Array.concat(south)
let nextCloud = Map.fromArray([
  ("NE", {cw: "S", ccw: "NW"}),
  ("S", {cw: "NW", ccw: "NE"}),
  ("NW", {cw: "NE", ccw: "S"}),
])
let bearing = (event: Fight.event) =>
  switch (Compass.measured(event.x), Compass.measured(event.y)) {
  | (Some(x), Some(y)) => Compass.bearingRadians(Fight.center, {x, y})
  | _ => None
  }

let noCloud = ({state}: context) => state.cloud->Null.toOption->Option.isNone
let hasCloud = ({state}: context) => state.cloud->Null.toOption->Option.isSome
let warnUnknown = (): decision<state> => {
  diagnostic: InsufficientEvidence,
  alerts: [authoredAlert("cloudUnknown", ~options=info)],
}
let warnSpawn = ({event, state}: context): decision<state> =>
  switch bearing(event) {
  | Some(angle) =>
    let dir = direction8(angle)
    if nextCloud->Map.has(dir) {
      let cloud: Fight.cloud = {id: event.id, angle, explosions: 0, waitingForMove: false}
      {
        state: {...state, cloud: Null.make(cloud)},
        alerts: [authoredAlert("cloud", ~options={...info, values: dict{"dir": dir}})],
      }
    } else {
      warnUnknown()
    }
  | None => warnUnknown()
  }

let cloudMoved = ({event, state}: motion) =>
  state.cloud
  ->Null.toOption
  ->Option.mapOr(false, cloud => cloud.id == event.id && cloud.waitingForMove)
let warnMove = ({event, state}: motion): decision<state> =>
  switch (
    state.cloud->Null.toOption,
    Compass.bearingRadians(Fight.center, {x: event.x, y: event.y}),
  ) {
  | (Some(cloud), Some(angle)) =>
    switch nextCloud->Map.get(direction8(cloud.angle)) {
    | None => {diagnostic: InsufficientEvidence}
    | Some(turn) =>
      let delta = angle -. cloud.angle
      let signed = Math.atan2(~y=Math.sin(delta), ~x=Math.cos(delta))
      if Math.abs(signed) < 0.0001 {
        {}
      } else {
        let clockwise = signed > 0.0
        let dir = clockwise ? turn.cw : turn.ccw
        let key = clockwise ? "cloudCw" : "cloudCcw"
        {
          state: {...state, cloud: Null.make({...cloud, waitingForMove: false})},
          alerts: [authoredAlert(key, ~options={...info, values: dict{"dir": dir}})],
        }
      }
    }
  | _ => {}
  }

let rememberExplosion = ({event, state}: context) =>
  switch (state.cloud->Null.toOption, bearing(event)) {
  | (Some(cloud), Some(angle)) =>
    let explosions = cloud.explosions + 1
    {...state, cloud: Null.make({...cloud, angle, explosions, waitingForMove: explosions < 5})}
  | _ => state
  }

let removedCloud = ({event, state}: context) =>
  state.cloud->Null.toOption->Option.mapOr(false, cloud => cloud.id == event.id)
let clearCloud = ({state}: context) => {...state, cloud: Null.null}

let firstTowersActive = ({state}: context) => state.towers == FirstWave
let clearFirstTowers = ({state}: context) => {...state, towers: Fight.SecondWave([])}
let nextTower = ({state, event}: context) =>
  switch state.towers {
  | SecondWave(towers) => !Array.includes(towers, event.location)
  | FirstWave | Complete => false
  }

let warnSecondTowers = ({state, event}: context): decision<state> =>
  switch state.towers {
  | FirstWave | Complete => {}
  | SecondWave(previous) =>
    let towers = previous->Array.concat([event.location])
    if towers->Array.length < 8 {
      {state: {...state, towers: SecondWave(towers)}}
    } else {
      let countIn = region =>
        towers
        ->Array.filter(location => region->Array.includes(HexFields.hexKey(location)))
        ->Array.length
      let nw = countIn(northwest)
      let ne = countIn(northeast)
      let key = if nw + ne == 0 {
        "towersSouth"
      } else if nw == 4 {
        "towersNW"
      } else if ne == 4 {
        "towersNE"
      } else {
        "unknown"
      }
      {state: {...state, towers: Complete}, alerts: [authoredAlert(key, ~options=info)]}
    }
  }

let rules = [
  bindCombatant({
    id: "tempest-spawn",
    eventKind: AddedCombatant,
    match: {npcNameId: One("13827")},
    condition: noCloud,
    postRun: warnSpawn,
  }),
  bindMotion({id: "tempest-move", eventKind: ActorMove, condition: cloudMoved, postRun: warnMove}),
  bindAbility({
    id: "tempest-explosion",
    eventKind: StartsUsing,
    match: {abilityId: One("A69B")},
    condition: hasCloud,
    updateState: rememberExplosion,
  }),
  observeActor({
    id: "tempest-removed",
    eventKind: RemovedCombatant,
    condition: removedCloud,
    updateState: clearCloud,
  }),
  bindMapEffect({
    id: "first-towers-gone",
    eventKind: MapEffect,
    match: {location: Many(locations), flags: One("00080004")},
    condition: firstTowersActive,
    updateState: clearFirstTowers,
  }),
  bindMapEffect({
    id: "second-towers",
    eventKind: MapEffect,
    match: {location: Many(locations), flags: One("00020001")},
    condition: nextTower,
    postRun: warnSecondTowers,
  }),
]
