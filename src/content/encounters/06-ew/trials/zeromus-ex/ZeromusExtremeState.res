type phase = | @as("one") OnePhase | @as("two") TwoPhase
type flare = | @as("stack") Stack | @as("spread") Spread
type lane = | @as("north") North | @as("middle") Middle | @as("south") South
type target = {id: string, name: string}
type state = {
  phase: phase,
  sableCount: int,
  pendingSable: Null.t<string>,
  blasts: dict<CompassGeometry.point>,
  blastWave: int,
  busters: array<string>,
  stack: Null.t<target>,
  forkedOnYou: bool,
  blackHoleOnYou: bool,
  flareMechanic: Null.t<flare>,
  noxTargets: array<string>,
  flow: Null.t<lane>,
}
type context = {state: state}
type cast = {abilityId: string}
type castContext = {state: state, event: cast}

let boss = "Zeromus"
let initialState = () => {
  phase: OnePhase,
  sableCount: 0,
  pendingSable: Null.null,
  blasts: Dict.make(),
  blastWave: 0,
  busters: [],
  stack: Null.null,
  forkedOnYou: false,
  blackHoleOnYou: false,
  flareMechanic: Null.null,
  noxTargets: [],
  flow: Null.null,
}

let laneKey = (value: lane) => (value :> string)
