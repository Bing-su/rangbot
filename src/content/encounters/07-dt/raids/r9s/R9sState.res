type coffinLane =
  | @as("outerWest") OuterWest
  | @as("innerWest") InnerWest
  | @as("innerEast") InnerEast
  | @as("outerEast") OuterEast

type state = {
  bats: BlastBeat.bats,
  coffins: array<coffinLane>,
  flails: array<CompassGeometry.point>,
  satisfiedCount: float,
  hellAwaitsAvoidUntilMs: Null.t<float>,
}
let initialState = () => {
  bats: BlastBeat.emptyRings,
  coffins: [],
  flails: [],
  satisfiedCount: 0.0,
  hellAwaitsAvoidUntilMs: Null.null,
}

type player = {id: option<string>, matches: string => bool}
type world = {player: player, combatStart: unit => option<PositionEvidence.combatStart>}
type event = {x: float, y: float, heading: float, id: string, count: string, targetId: string}
type context = {state: state, world: world, event: event, nowMs: float}

@val external parseInt: (string, int) => float = "parseInt"
