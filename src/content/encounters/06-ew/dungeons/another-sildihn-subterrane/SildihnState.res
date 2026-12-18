type puff = {effect: string, direction: string, y: float}
type silkie = {
  suds: Null.t<string>,
  puffRound: int,
  puffs: dict<puff>,
  pendingPuffs: dict<string>,
  soapRound: int,
  lastSoapAction: Null.t<string>,
  beaterRound: int,
  spreeRound: int,
  safeAfterBait: Null.t<string>,
}
type mirage = {line: int, x: float, y: float}
type fate = {gold: float, silver: float}
type beams = {gold?: array<int>, silver?: array<int>}
type echo = {id: string, name: string}
type scream = {effect: string, name: string}
type gladiator = {
  mirage: Null.t<mirage>,
  lingering: bool,
  spreadFirst: Null.t<bool>,
  echo: Null.t<echo>,
  accursedVisage: bool,
  fate: fate,
  beams: dict<beams>,
  scream: dict<scream>,
}
type color = | @as("blue") Blue | @as("orange") Orange
let colorKey = (value: color) => (value :> string)
type shadow = {
  round: int,
  fonts: int,
  brand: Null.t<int>,
  brands: dict<string>,
  nextSecondColor: Null.t<color>,
  lastPersonalCut: Null.t<float>,
  fifthColor: Null.t<color>,
  fifthCuts: int,
  fifthWaves: int,
}
type state = {silkie: silkie, gladiator: gladiator, shadow: shadow}
type context = CombatContext.input<state>

let initialSilkie = () => {
  suds: Null.null,
  puffRound: 0,
  puffs: dict{},
  pendingPuffs: dict{},
  soapRound: 0,
  lastSoapAction: Null.null,
  beaterRound: 0,
  spreeRound: 0,
  safeAfterBait: Null.null,
}
let emptyFate = (): fate => {gold: 0.0, silver: 0.0}
let initialGladiator = () => {
  mirage: Null.null,
  lingering: false,
  spreadFirst: Null.null,
  echo: Null.null,
  accursedVisage: false,
  fate: emptyFate(),
  beams: dict{},
  scream: dict{},
}
let initialShadow = () => {
  round: 0,
  fonts: 0,
  brand: Null.null,
  brands: dict{},
  nextSecondColor: Null.null,
  lastPersonalCut: Null.null,
  fifthColor: Null.null,
  fifthCuts: 0,
  fifthWaves: 0,
}
let initialState = () => {
  silkie: initialSilkie(),
  gladiator: initialGladiator(),
  shadow: initialShadow(),
}
