module Board = ZoraalJaBoard
module Track = ZoraalJaExtremeTrack
module Knockaround = ZoraalJaExtremeKnockaround

type phase =
  | @as("arena") Arena | @as("swords") Swords | @as("lines") Lines | @as("knockaround") Knockaround
type side = | @as("left") Left | @as("right") Right
type state = {
  phase: phase,
  vollokUnsafe: array<Board.tile>,
  trackLayout: Track.layout,
  trackSwords: array<Board.position>,
  drumTargets: TargetWindow.t,
  drumFar: Null.t<bool>,
  knockPlatform: Null.t<Board.platform>,
  unsafeQuadrants: array<Knockaround.quadrant>,
  cantTakeTornadoJump: bool,
  halfCircuitSide: Null.t<side>,
  seenHalfCircuit: bool,
}
type context = {state: state}
type cast = {...Board.optionalPosition, abilityId: string, targetId: string}
type castContext = {event: cast, state: state}

let initialState = () => {
  phase: Arena,
  vollokUnsafe: [],
  trackLayout: Track.emptyLayout(),
  trackSwords: [],
  drumTargets: TargetWindow.closed,
  drumFar: Null.null,
  knockPlatform: Null.null,
  unsafeQuadrants: [],
  cantTakeTornadoJump: false,
  halfCircuitSide: Null.null,
  seenHalfCircuit: false,
}

let asSword = (value: cast) => (value :> Board.optionalPosition)
