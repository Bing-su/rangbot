open EncounterDefinition

type phase = | @as("messengers") Messengers | @as("darkLight") DarkLight | @as("letter") Letter
type color = | @as("dark") Dark | @as("light") Light
type range = Near | Far
type upheld = {sourceId: string, targetId: string, name: string}
type bond = {buddyId: string, buddyName: string, name: string, range: range}
type dike = {atMs: float, abilityId: string, onYou: bool, called: bool}
type state = {
  offset: Null.t<float>,
  phase: Null.t<phase>,
  upheld: array<upheld>,
  divisive: Null.t<color>,
  colors: dict<color>,
  bonds: dict<bond>,
  darkLightCalled: bool,
  cylinders: dict<int>,
  styx: int,
  dike: Null.t<dike>,
}
type actor = {id: option<string>, matches: string => bool, role: unit => option<string>}
type player = {id: option<string>, matches: string => bool, isRole: string => bool}
type world = {actor: string => actor, player: player}
type event = {
  abilityId: string,
  targetId: string,
  target: string,
  sourceId: string,
  source: string,
  markerId: string,
  effectId: string,
  id: string,
}
type context = {state: state, event: event, world: world, nowMs: float}

let boss = "Themis"
let displayName = name => name == "" ? "???" : name
let initialState = (): state => {
  offset: Null.null,
  phase: Null.null,
  upheld: [],
  divisive: Null.null,
  colors: Dict.make(),
  bonds: Dict.make(),
  darkLightCalled: false,
  cylinders: Dict.make(),
  styx: 4,
  dike: Null.null,
}

let phases = matchAbility([("8219", Messengers), ("81FE", DarkLight), ("87D2", Letter)])
let castId = "phase"
let impactId = "phase-impact"
let onPhaseChange: taskCancellation = {triggerId: Many([castId, impactId])}

// Repeated evidence must not reset a collection or cancel a pending warning.
let advances = ({state, event}: context) =>
  switch (state.phase->Null.toOption, phases.get(event.abilityId)) {
  | (None, Some(_))
  | (Some(Messengers), Some(DarkLight | Letter))
  | (Some(DarkLight), Some(Letter)) => true
  | _ => false
  }

let changePhase = ({state, event}: context) => {
  ...state,
  phase: phases.get(event.abilityId)->Null.fromOption,
  upheld: [],
  divisive: Null.null,
  cylinders: Dict.make(),
  colors: Dict.make(),
  bonds: Dict.make(),
  darkLightCalled: false,
}

let phaseRule = (id, eventKind) =>
  bindAbility({
    id,
    eventKind,
    match: {abilityId: Many(phases.keys), source: boss},
    condition: advances,
    updateState: changePhase,
  })
let phaseRules = [phaseRule(castId, StartsUsing), phaseRule(impactId, ActionEffect)]
