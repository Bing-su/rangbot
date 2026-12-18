type batRing = | @as("inner") Inner | @as("middle") Middle
type coffinLane =
  | @as("outerWest") OuterWest
  | @as("innerWest") InnerWest
  | @as("innerEast") InnerEast
  | @as("outerEast") OuterEast

type bat = {actorId: string, direction: Null.t<string>}
type bats = {inner: array<bat>, middle: array<bat>}
let emptyRings = {inner: [], middle: []}
type state = {
  bats: bats,
  coffins: array<coffinLane>,
  flails: array<CompassGeometry.point>,
  satisfiedCount: float,
  hellAwaitsAvoidUntilMs: Null.t<float>,
}
let initialState = () => {
  bats: emptyRings,
  coffins: [],
  flails: [],
  satisfiedCount: 0.0,
  hellAwaitsAvoidUntilMs: Null.null,
}

type player = {id: option<string>, matches: string => bool}
type world = {player: player, combatStart: unit => option<PositionEvidence.combatStart>}
type event = {x: float, y: float, heading: float, id: string, count: string, targetId: string}
type context = {state: state, world: world, event: event, nowMs: float}
type batContext = {state: state, world: PositionEvidence.world, event: event}

@val external parseInt: (string, int) => float = "parseInt"
