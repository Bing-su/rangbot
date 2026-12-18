type shadow = | @as("spread") Spread | @as("stack") Stack
type stack = | @as("partner") Partner | @as("healer") Healer
type sphere = {x: float, y: float, time: float, side: string}
type state = {
  shadow: Null.t<shadow>,
  spheres: dict<sphere>,
  clones: array<string>,
  galeSafeSpots: array<string>,
  firstStack: Null.t<stack>,
  secondStack: Null.t<stack>,
  terrastormCount: int,
  meteor: Null.t<string>,
  arcticSlots: array<string>,
  arcticRound: int,
  arcticSafe: array<string>,
  descentTargets: array<string>,
}
type context = {state: state}
type cast = {abilityId: string}
type castContext = {state: state, event: cast}
type mapEvent = {location: string}
type mapContext = {state: state, event: mapEvent}

let boss = "Golbez"
let initialState = () => {
  shadow: Null.null,
  spheres: Dict.make(),
  clones: [],
  galeSafeSpots: [],
  firstStack: Null.null,
  secondStack: Null.null,
  terrastormCount: 0,
  meteor: Null.null,
  arcticSlots: [],
  arcticRound: 0,
  arcticSafe: [],
  descentTargets: [],
}

let stackKey = (value: stack) => (value :> string)
