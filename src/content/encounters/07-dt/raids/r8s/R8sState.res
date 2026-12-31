module Compass = CompassGeometry
module Evidence = PositionEvidence

type assignment = Closed | Waiting | PersonalSpread | StackOn({id: string, name: string})
type twofold = {you: Null.t<bool>, side: Null.t<string>, wave: int}
let emptyTwofold = () => {you: Null.null, side: Null.null, wave: 0}

type circuit = {start: int, platform: Null.t<int>, wave: int}
type state = {
  platforms: Null.t<int>,
  phase: string,
  purgeTarget: Null.t<string>,
  group: int,
  element: Null.t<string>,
  predation: int,
  surges: int,
  firstTarget: Null.t<string>,
  markerWave: int,
  assignment: assignment,
  shadowCount: Null.t<int>,
  cleaves: dict<string>,
  dash: Null.t<int>,
  galeCount: int,
  galePersonal: bool,
  decayCount: int,
  towerAxis: Null.t<string>,
  diagonal: Null.t<string>,
  crossing: array<string>,
  uv: bool,
  beams: array<string>,
  hero: Null.t<string>,
  twofold: twofold,
  circuitClock: Null.t<string>,
  circuit: Null.t<circuit>,
  barrage: array<string>,
}
type event = {
  abilityId: string,
  castTimeMs: float,
  durationMs: float,
  effectId: string,
  id: string,
  markerId: string,
  sourceId: string,
  targetId: string,
  target: string,
  x?: Compass.logCoordinate,
  y?: Compass.logCoordinate,
}
type player = {id: option<string>, matches: string => bool}
type world = {...Evidence.world, player: player}
type context = {event: event, state: state, world: world, nowMs: float}
type captured<'value> = {...context, capture: 'value, query?: PositionQueryFields.outcome}
type positioned = {...context, query?: PositionQueryFields.outcome}
type extraEvent = {id: string, x: float, y: float, heading: float}
type extra = {
  event: extraEvent,
  state: state,
  world: world,
  nowMs: float,
  query?: PositionQueryFields.outcome,
}

let initialState = () => {
  platforms: Null.null,
  phase: "one",
  purgeTarget: Null.null,
  group: 0,
  element: Null.null,
  predation: 0,
  surges: 0,
  firstTarget: Null.null,
  markerWave: 0,
  assignment: Closed,
  shadowCount: Null.null,
  cleaves: Dict.make(),
  dash: Null.null,
  galeCount: 0,
  galePersonal: false,
  decayCount: 0,
  towerAxis: Null.null,
  diagonal: Null.null,
  crossing: [],
  uv: false,
  beams: [],
  hero: Null.null,
  twofold: emptyTwofold(),
  circuitClock: Null.null,
  circuit: Null.null,
  barrage: [],
}

let evidenceWorld = (value: world) => (value :> Evidence.world)
let boss = "Howling Blade"
let center: Compass.point = {x: 100.0, y: 100.0}
let personal = ({event, world}: context) => world.player.matches(event.targetId)
let castDuration = ({event}: context) => event.castTimeMs
let receiveDuration = ({event}: context) => event.durationMs
