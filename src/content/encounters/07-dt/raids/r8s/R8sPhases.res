open EncounterDefinition
type context = R8sState.context
let boss = R8sState.boss

let phases = matchAbility([
  ("A3C8", "adds"),
  ("A3CB", "rage"),
  ("A3C1", "moonlight"),
  ("A471", "twofold"),
  ("A477", "champion"),
  ("A478", "champion"),
])
let cancelPhaseWork: taskCancellation = {triggerId: Many(["phase", "phase-two"])}
let cancelCircuit: taskCancellation = {triggerId: Many(["phase", "phase-two", "circuit-end"])}

let enterPhase = (state: R8sState.state, phase) => {
  ...state,
  phase,
  twofold: R8sState.emptyTwofold(),
  circuit: Null.null,
}

let changePhase = ({state, event}: context) => {
  let phase = phases.require(event.abilityId)
  let moonlight = phase == "moonlight" ? Null.make(0) : Null.null
  {
    ...enterPhase(state, phase),
    group: 0,
    element: Null.null,
    predation: 0,
    surges: 0,
    firstTarget: Null.null,
    markerWave: 0,
    assignment: Closed,
    shadowCount: moonlight,
    cleaves: Dict.make(),
    dash: moonlight,
    barrage: [],
  }
}

let enterTwo = ({state}: context) => {
  ...enterPhase(state, "two"),
  assignment: Closed,
  platforms: Null.make(state.platforms->Null.toOption->Option.getOr(5)),
  purgeTarget: Null.null,
}
let inChampion = ({state}: context) => state.phase == "champion"
let endCircuit = ({state}: context) => {
  ...enterPhase(state, "two"),
  beams: [],
  barrage: [],
  uv: false,
}

let rules = [
  bindAbility({
    id: "phase",
    eventKind: StartsUsing,
    match: {abilityId: Many(phases.keys), source: boss},
    suppressMs: Fixed(1000.0),
    updateState: changePhase,
  }),
  bindExecution({
    id: "phase-two",
    eventKind: ActionExecution,
    match: {abilityId: One("A82D"), source: boss},
    updateState: enterTwo,
  }),
  bindExecution({
    id: "circuit-end",
    eventKind: ActionExecution,
    match: {abilityId: One("A45A"), source: boss},
    condition: inChampion,
    updateState: endCircuit,
  }),
]
