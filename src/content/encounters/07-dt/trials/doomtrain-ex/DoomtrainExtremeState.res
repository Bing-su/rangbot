module Geometry = DoomtrainGeometry

type phase =
  | @as("car1") Car1
  | @as("car2") Car2
  | @as("adds") Adds
  | @as("car3") Car3
  | @as("car4") Car4
  | @as("car5") Car5
  | @as("car6") Car6
type stored = | @as("pairs") Pairs | @as("spread") Spread
type turret = | @as("west") West | @as("east") East
type speed = | @as("slow") Slow | @as("fast") Fast
type train = {id: string, speed: speed}
type assignment = {direction: Null.t<Geometry.trainDirection>, cleaveOnMe: bool}
let emptyAssignment = {direction: Null.null, cleaveOnMe: false}

type state = {
  phase: phase,
  stored: Null.t<stored>,
  turretSide: Null.t<turret>,
  car2Count: int,
  car6Count: int,
  psychokinesisCount: int,
  train: Null.t<train>,
  assignment: assignment,
  hailActorId: Null.t<string>,
  findingHailActor: bool,
  hailLanding: Geometry.cardinal,
  hailMoves: Geometry.hailMoves,
  hailArmed: bool,
}
type context = {state: state}
type cast = {abilityId: string, x?: CompassGeometry.logCoordinate}
type castContext = {state: state, event: cast}
type player = {matches: string => bool}
type actor = {matches: string => bool}
type world = {actor: string => actor, actorPosition: ActorPositionEvidence.read}
type move = {id: string, moveType: string, x: float, y: float}
type moveContext = {state: state, event: move, world: world}

let initialState = () => {
  phase: Car1,
  stored: Null.null,
  turretSide: Null.null,
  car2Count: 0,
  car6Count: 0,
  psychokinesisCount: 0,
  train: Null.null,
  assignment: emptyAssignment,
  hailActorId: Null.null,
  findingHailActor: false,
  hailLanding: N,
  hailMoves: Four,
  hailArmed: true,
}

let storedKey = (value: stored) => (value :> string)
let turretKey = (value: turret) => (value :> string)
