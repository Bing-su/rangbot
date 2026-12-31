open EncounterDefinition
module Fight = P12sState
module Evidence = PositionEvidence
type state = Fight.state
type context = Fight.context
type cloneCapture = {actor: Null.t<Evidence.reference>}
type cloneContext = Fight.captured<cloneCapture>

let athena = Fight.athena
let pallas = Fight.pallas
let doorPhases = matchAbility([
  ("82DA", "superchain1"),
  ("82F5", "palladion"),
  ("86FA", "superchain2a"),
  ("86FB", "superchain2b"),
])
let cloneFreshness: Evidence.options = {maxAgeMs: 1000.0}
let cloneTiming: Evidence.timing = {maxAgeMs: 1000.0, timeoutMs: 500.0}

let firstParadeigma = bindPositionExecution({
  id: "paradeigma-clones",
  eventKind: ActionExecution,
  match: {abilityId: One("8314"), source: "Thymou Idea"},
  condition: ({state}: cloneContext) => state.paradeigma == 1,
  delayMs: Fixed(500.0),
  suppressMs: Fixed(10000.0),
  capture: ({event, world}: cloneContext) => {actor: world.actor(Some(event.sourceId)).reference},
  request: ({world, capture}: cloneContext) =>
    Evidence.missingPositionRequest(
      Fight.evidenceWorld(world),
      [capture.actor],
      cloneFreshness,
      cloneTiming,
    ),
  postRun: (context: cloneContext) => {
    let {world, capture} = context
    let side = switch Evidence.sample(
      Fight.evidenceWorld(world),
      capture.actor,
      cloneFreshness,
      context.query,
    ) {
    | Some(position) => position.y > 100.0 ? "S" : "N"
    | None => "unknown"
    }
    {
      alerts: [
        authoredAlert("paradeigmaClones", ~options={severity: Info, values: dict{"side": side}}),
      ],
    }
  },
})

let changeDoorPhase = ({state, event}: context) =>
  switch doorPhases.get(event.abilityId) {
  | Some(phase) => {...state, phase: Null.make(phase), chain: Fight.newSuperchain()}
  | None => state
  }

let missingMarker = ({state}: context) => state.calibration == Unanchored
let expectDoorMarker = ({state, event}: context) => {
  let marker = P12sWings.calibration.require(event.abilityId)
  {...state, calibration: Expecting(Int.toFloat(marker))}
}
let expectFinalMarker = ({state}: context) =>
  switch state.calibration {
  | Calibrated(_) => state
  | Unanchored | Expecting(_) => {...state, calibration: Expecting(Fight.graspMarker)}
  }

let learnOffset = ({state, event}: context) =>
  switch state.calibration {
  | Expecting(expected) => {
      ...state,
      calibration: Calibrated(Float.parseInt(event.markerId, ~radix=16) -. expected),
    }
  | Unanchored | Calibrated(_) => state
  }

type finalPhase = Gaiaochos | Classical | Caloric | Pangenesis
let gaiaochosId = "8326"
let classicalId = "8331"
let caloricId = "8338"
let finalPhases = matchAbility([
  (gaiaochosId, Gaiaochos),
  (classicalId, Classical),
  (caloricId, Caloric),
  ("833F", Pangenesis),
])

let changeFinalPhase = ({state, event}: context) =>
  switch finalPhases.require(event.abilityId) {
  | Gaiaochos =>
    let gaiaochos = Fight.newGaiaochos(state.gaiaochos.round + 1)
    {...state, gaiaochos, phase: Null.make(gaiaochos.round == 1 ? "gaiaochos1" : "gaiaochos2")}
  | Classical =>
    let classical = Fight.newClassical(state.classical.round + 1)
    {...state, classical, phase: Null.make(classical.round == 1 ? "classical1" : "classical2")}
  | Caloric =>
    let caloric = Fight.newCaloric(state.caloric.round + 1)
    let caloric = caloric.round == 1 ? {...caloric, beacons: state.caloric.beacons} : caloric
    {...state, phase: Null.make("caloric"), caloric}
  | Pangenesis => {...state, phase: Null.make("pangenesis"), genesis: Fight.newGenesis()}
  }

let lifecycle = [
  bindAbility({
    id: "athena-phase",
    eventKind: StartsUsing,
    match: {source: athena, abilityId: Many(doorPhases.keys)},
    updateState: changeDoorPhase,
  }),
  bindAbility({
    id: "athena-first-wing-marker",
    eventKind: StartsUsing,
    match: {abilityId: Many(P12sWings.calibration.keys), source: athena},
    condition: missingMarker,
    updateState: expectDoorMarker,
  }),
  bindAbility({
    id: "pallas-opening",
    eventKind: StartsUsing,
    match: {abilityId: One("8682"), source: pallas},
    updateState: expectFinalMarker,
  }),
  bindMarkerObserver({id: "marker-offset", eventKind: HeadMarker, updateState: learnOffset}),
  bindAbility({
    id: "pallas-phase",
    eventKind: StartsUsing,
    match: {abilityId: Many(finalPhases.keys), source: pallas},
    updateState: changeFinalPhase,
  }),
]

let countParadeigma = ({state}: context) => {...state, paradeigma: state.paradeigma + 1}
let secondParadeigma = ({state}: context) => state.paradeigma == 2
let warnRays = ({event}: context): decision<state> =>
  switch CompassGeometry.measured(event.x) {
  | Some(x) =>
    let x = Math.round(x)
    let east = x > 110.0 || (x >= 90.0 && x < 100.0)
    {alerts: [authoredAlert(east ? "insideEastOutsideWest" : "insideWestOutsideEast")]}
  | None => {diagnostic: InsufficientEvidence}
  }

let warnTankParty = ({event, world}: context): decision<state> => {
  let tanksIn = event.abilityId == "82FF"
  let tank = world.player.isRole("tank")
  let key = switch (tanksIn, tank) {
  | (true, true) => "tanksIn"
  | (true, false) => "partyOut"
  | (false, true) => "tanksOut"
  | (false, false) => "partyIn"
  }
  {alerts: [authoredAlert(key)]}
}

let rules = [
  onCast("on-the-soul", {abilityId: One("8304"), source: athena}, aoe()),
  onCast(
    "ultima",
    {abilityId: Many(["8682", "86F6"]), source: pallas},
    aoe(~options={severity: Alert}, ()),
  ),
  bindAbility({
    id: "paradeigma",
    eventKind: StartsUsing,
    match: {abilityId: One("82ED"), source: athena},
    updateState: countParadeigma,
  }),
  bindAbility({
    id: "paradeigma-rays",
    eventKind: StartsUsing,
    match: {abilityId: One("82EE"), source: "Anthropos"},
    condition: secondParadeigma,
    suppressMs: Fixed(1000.0),
    postRun: warnRays,
  }),
  bindAbility({
    id: "tank-party-position",
    eventKind: StartsUsing,
    match: {abilityId: Many(["82FF", "82FE"]), source: athena},
    postRun: warnTankParty,
  }),
]->Array.concat([firstParadeigma])
