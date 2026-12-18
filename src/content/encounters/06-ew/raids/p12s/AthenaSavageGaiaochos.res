open EncounterDefinition
module Fight = AthenaSavageState
module Compass = CompassGeometry
type state = Fight.state
type context = Fight.context
let pallas = Fight.pallas

let direction8 = CompassGeometry.direction8
let directions8 = CompassGeometry.directions8
let rotate8 = CompassGeometry.rotate8

let rayCenter: Compass.point = {x: 100.0, y: 90.0}
let secondRayDirections = Map.fromArray([
  ("N", ("W", "E")),
  ("NE", ("NW", "SE")),
  ("E", ("N", "S")),
  ("SE", ("NE", "SW")),
  ("S", ("W", "E")),
  ("SW", ("NW", "SE")),
  ("W", ("N", "S")),
  ("NW", ("NE", "SW")),
])
let geocentrismCast = Map.fromArray([
  ("8329", "vertical"),
  ("832A", "circle"),
  ("832B", "horizontal"),
])
let firstGaiaochos = (state: state) => Fight.inPhase(state, "gaiaochos1")
let secondGaiaochos = (state: state) => Fight.inPhase(state, "gaiaochos2")
let inGaiaochos = ({state}: context) => firstGaiaochos(state) || secondGaiaochos(state)
let laterGaiaochos = ({state}: context) => secondGaiaochos(state)
let notLinked = ({state}: context) => !state.gaiaochos.linked
let safePair = (first, second) =>
  authoredAlert(
    "raySafe",
    ~options={severity: Info, values: dict{"first": first, "second": second}},
  )

let firstRay = (state: state, cloneId, direction): decision<state> =>
  switch cloneId {
  | Some(id) if state.gaiaochos.clones->Dict.keysToArray->Array.length < 3 =>
    let clones = Dict.copy(state.gaiaochos.clones)
    clones->Dict.set(id, direction)
    let positions = clones->Dict.valuesToArray
    let next = {...state, gaiaochos: {...state.gaiaochos, clones}}
    if positions->Array.length < 3 {
      {state: next}
    } else {
      let unsafe =
        positions->Array.flatMap(position => [position, rotate8(position, 4.0)])->Set.fromArray
      let safe = directions8->Array.filter(position => !(unsafe->Set.has(position)))
      let alerts = switch safe {
      | [earlier, later] => [earlier < later ? safePair(earlier, later) : safePair(later, earlier)]
      | _ => []
      }
      {state: next, alerts}
    }
  | _ => {}
  }

let warnRay = ({state, event, world}: context): decision<state> => {
  let direction = switch (Compass.measured(event.x), Compass.measured(event.y)) {
  | (Some(x), Some(y)) => Compass.bearingRadians(rayCenter, {x, y})->Option.map(direction8)
  | _ => None
  }
  switch direction {
  | Some(direction) if secondGaiaochos(state) =>
    switch secondRayDirections->Map.get(direction) {
    | Some((first, second)) => {alerts: [safePair(first, second)]}
    | None => {diagnostic: InsufficientEvidence}
    }
  | Some(direction) => firstRay(state, world.actor(Some(event.sourceId)).id, direction)
  | None => {diagnostic: InsufficientEvidence}
  }
}

let warnGeocentrism = ({state, event}: context): decision<state> =>
  switch geocentrismCast->Map.get(event.abilityId) {
  | Some(position) if firstGaiaochos(state) => {alerts: [authoredAlert(position)]}
  | Some(position) => {
      state: {...state, gaiaochos: {...state.gaiaochos, geocentrism: Null.make(position)}},
    }
  | None => {}
  }

let warnPartner = ({state, event, world}: context): decision<state> => {
  let fromYou = world.player.matches(Some(event.sourceId))
  if !fromYou && !world.player.matches(Some(event.targetId)) {
    {}
  } else {
    let partner = fromYou ? event.target : event.source
    if firstGaiaochos(state) {
      {
        alerts: [
          authoredAlert(
            "breakTether",
            ~options={durationMs: 4000.0, values: dict{"partner": partner}},
          ),
        ],
      }
    } else {
      let geocentrism = state.gaiaochos.geocentrism->Null.toOption->Option.getOr("unknown")
      {
        state: {...state, gaiaochos: {...state.gaiaochos, linked: true}},
        alerts: [
          authoredAlert(
            "breakTetherGeocentrism",
            ~options={
              durationMs: 6000.0,
              values: dict{"partner": partner, "geocentrism": geocentrism},
            },
          ),
        ],
      }
    }
  }
}

let rememberBlowTarget = ({state, event, world}: context) =>
  switch world.actor(Some(event.targetId)).id {
  | Some(target) if !(state.gaiaochos.targets->Array.includes(target)) => {
      ...state,
      gaiaochos: {...state.gaiaochos, targets: state.gaiaochos.targets->Array.concat([target])},
    }
  | _ => state
  }

let warnBlow = ({state, world}: context): decision<state> => {
  let stretch = state.gaiaochos.targets->Array.some(id => world.player.matches(Some(id)))
  let alert = stretch
    ? authoredAlert("stretchTether", ~options={severity: Info})
    : authoredAlert("blockTether")
  {state: {...state, gaiaochos: {...state.gaiaochos, targets: []}}, alerts: [alert]}
}

let rules = [
  onCast(
    "gaiaochos-aoe",
    {abilityId: One("8326"), source: pallas},
    bigAoe(~options={severity: Alert}, ()),
  ),
  bindAbility({
    id: "summon-darkness-preposition",
    eventKind: StartsUsing,
    match: {abilityId: One("832F"), source: pallas},
    condition: notLinked,
    alert: authoredAlert("stackForTethers", ~options={severity: Info}),
  }),
  bindAbility({
    id: "ultima-ray",
    eventKind: StartsUsing,
    match: {abilityId: One("8330"), source: "Hemitheos"},
    condition: inGaiaochos,
    postRun: warnRay,
  }),
  bindAbility({
    id: "geocentrism",
    eventKind: StartsUsing,
    match: {abilityId: Many(["8329", "832A", "832B"]), source: pallas},
    condition: inGaiaochos,
    postRun: warnGeocentrism,
  }),
  bindTether({
    id: "gaiaochos-player-tether",
    eventKind: Tether,
    match: {id: One("0009")},
    condition: inGaiaochos,
    postRun: warnPartner,
  }),
  bindTether({
    id: "ultima-blow-tethers",
    eventKind: Tether,
    match: {id: One("0001")},
    condition: laterGaiaochos,
    updateState: rememberBlowTarget,
  }),
  bindTether({
    id: "ultima-blow-warning",
    eventKind: Tether,
    match: {id: One("0001")},
    condition: laterGaiaochos,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(5000.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("pallas-phase")}},
    postRun: warnBlow,
  }),
]
