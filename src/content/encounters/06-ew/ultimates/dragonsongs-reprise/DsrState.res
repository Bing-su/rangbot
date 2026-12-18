module Input = CombatContext
module Compass = CompassGeometry

let thordan = "King Thordan"
let nidhogg = "Nidhogg"
let hraesvelgr = "Hraesvelgr"
let dragonKing = "Dragon-king Thordan"
let grinnaux = "Ser Grinnaux"
let adelphel = "Ser Adelphel"
let janlenoux = "Ser Janlenoux"
let center: Compass.point = {x: 100.0, y: 100.0}

type phase =
  | @as("door") Door
  | @as("prison") Prison
  | @as("thordan") Thordan
  | @as("nidhogg") Nidhogg
  | @as("rescue") Rescue
  | @as("thordan-return") ThordanReturn
  | @as("dragons") Dragons
  | @as("dragon-king") DragonKing
type player = {id: string, name: string}
type chainMark =
  | @as("circle") Circle | @as("triangle") Triangle | @as("square") Square | @as("cross") Cross
let markKey = (value: chainMark) => (value :> string)

type diveDirection = | @as("circle") Circle | @as("up") Up | @as("down") Down
let diveDirectionKey = (value: diveDirection) => (value :> string)
type dive = {number?: int, direction?: diveDirection, x?: float, arrowGroup?: int}
type side = | @as("west") West | @as("middle") Middle | @as("east") East
let sideKey = (value: side) => (value :> string)
type move = | @as("in") In | @as("out") Out | @as("unknown") Unknown
let moveKey = (value: move) => (value :> string)
type markedPlayer = {...player, mark: chainMark}
type headedPoint = {...Compass.point, heading: float}
type giga = {center?: headedPoint, first?: Compass.point, second?: Compass.point}
type actorReference = Null.t<PositionEvidence.reference>
type state = {
  phase: phase,
  markerOffset: Null.t<float>,
  emptyDimension: bool,
  adelphel: actorReference,
  adelphelJumped: bool,
  brightwing: int,
  knights: dict<array<PositionEvidence.reference>>,
  swordOne: Null.t<player>,
  swordTwo: Null.t<player>,
  meteors: array<player>,
  dives: dict<dive>,
  previousDive: dict<side>,
  diveWave: int,
  eyeOfTyrant: int,
  pendingEye: int,
  inOut: move,
  waitingGeirskogul: bool,
  stackAfterGeirskogul: bool,
  eyeDive: int,
  thunder: array<player>,
  doom: array<player>,
  deathChains: dict<markedPlayer>,
  glows: array<string>,
  dragon: actorReference,
  wings: int,
  spreads: array<string>,
  stacks: array<string>,
  flameCalled: bool,
  vow: Null.t<player>,
  giga: giga,
}

let initialState = (): state => {
  phase: Door,
  markerOffset: Null.null,
  emptyDimension: false,
  adelphel: Null.null,
  adelphelJumped: false,
  brightwing: 1,
  knights: dict{},
  swordOne: Null.null,
  swordTwo: Null.null,
  meteors: [],
  dives: dict{},
  previousDive: dict{},
  diveWave: 0,
  eyeOfTyrant: 0,
  pendingEye: 0,
  inOut: Unknown,
  waitingGeirskogul: false,
  stackAfterGeirskogul: false,
  eyeDive: 1,
  thunder: [],
  doom: [],
  deathChains: dict{},
  glows: [],
  dragon: Null.null,
  wings: 0,
  spreads: [],
  stacks: [],
  flameCalled: false,
  vow: Null.null,
  giga: {},
}

let slashMarker = 234.0
let tripleLeapMarker = 330.0
let chainByMarker = (marker): option<chainMark> =>
  switch marker {
  | 281.0 => Some(Circle)
  | 282.0 => Some(Triangle)
  | 283.0 => Some(Square)
  | 284.0 => Some(Cross)
  | _ => None
  }

type event = {...Input.event, name: string}
type context = {
  state: state,
  event: event,
  world: Input.world,
  nowMs: float,
  query: option<PositionQueryFields.outcome>,
}
type captured<'capture> = {...context, capture: 'capture}
let markerId = ({state, event}: context) =>
  state.markerOffset
  ->Null.toOption
  ->Option.map(offset => Input.parseInt(event.markerId, 16) -. offset)
let isYou = ({world, event}: context) => world.player.matches(event.targetId)
let playerTarget = (event: event): player => {id: event.targetId, name: event.target}

let direction8 = CompassGeometry.direction8
let rotate8 = CompassGeometry.rotate8
let octant = point => Compass.bearingRadians(center, point)->Option.map(direction8)

let positionWindowMs = 500.0
let position = (world, reference, sampleFromMs, query) =>
  PositionEvidence.sample(
    Input.positionWorld(world),
    reference,
    {maxAgeMs: positionWindowMs, notBeforeMs: sampleFromMs},
    query,
  )
let requestPosition = (reference: actorReference, sampleFromMs) =>
  reference
  ->Null.toOption
  ->Option.map(actor =>
    PositionQueryFields.actors({
      actorIds: [actor.id],
      notBeforeMs: sampleFromMs,
      maxAgeMs: positionWindowMs,
      timeoutMs: positionWindowMs,
    })
  )
