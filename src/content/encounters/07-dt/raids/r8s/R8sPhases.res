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

let clearTwofold = (state: R8sState.state) => {
  ...state,
  twofoldYou: Null.null,
  twofoldSide: Null.null,
  twofoldWave: 0,
}

let changePhase = ({state, event}: context) => {
  let moonlight = event.abilityId == "A3C1" ? Null.make(0) : Null.null
  {
    ...clearTwofold(state),
    phase: phases.get(event.abilityId)->Option.getOr(state.phase),
    group: 0,
    element: Null.null,
    predation: 0,
    surges: 0,
    firstTarget: Null.null,
    markerWave: 0,
    spread: false,
    stack: Null.null,
    shadowCount: moonlight,
    cleaves: Dict.make(),
    dash: moonlight,
    barrage: [],
    circuitStart: Null.null,
    circuitPlatform: Null.null,
    circuitWave: 0,
  }
}

let enterTwo = ({state}: context) => {
  ...clearTwofold(state),
  phase: "two",
  platforms: Null.make(state.platforms->Null.toOption->Option.getOr(5)),
  purgeTarget: Null.null,
}
let inChampion = ({state}: context) => state.phase == "champion"
let endCircuit = ({state}: context) => {
  ...clearTwofold(state),
  phase: "two",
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
