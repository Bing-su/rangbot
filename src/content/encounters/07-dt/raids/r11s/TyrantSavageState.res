type weaponKind =
  | @as("healerGroups") HealerGroups
  | @as("stack") Stack
  | @as("protean") Protean
external weaponKey: weaponKind => string = "%identity"

type weapon = {
  id: string,
  @as("type") kind: weaponKind,
  x: float,
  y: float,
  heading: float,
  sampledAtMs?: float,
}

type phase =
  | @as("one") One
  | @as("arenaSplit") ArenaSplit
  | @as("avalanche") Avalanche
  | @as("ecliptic") Ecliptic
type stardust = | @as("spread") Spread | @as("stack") Stack
type meteorain = | @as("westIn") WestIn | @as("westOut") WestOut
type domination = {vertical: int, horizontal: int, safe: array<string>}
type state = {
  phase: phase,
  weapons: array<weapon>,
  weaponMechCount: int,
  voidStardust: Null.t<stardust>,
  assaultEvolvedCount: int,
  domination: domination,
  maelstromCount: int,
  hasMeteor: bool,
  fireballCount: int,
  meteorain: Null.t<meteorain>,
  stretch: Null.t<string>,
  tethers: array<string>,
  calledTether: bool,
  calledBait: bool,
  hasAtomic: bool,
  heartbreakerCount: int,
  heartbreakerKnown: bool,
}
let initialState = () => {
  phase: One,
  weapons: [],
  weaponMechCount: 0,
  voidStardust: Null.null,
  assaultEvolvedCount: 0,
  domination: {vertical: 0, horizontal: 0, safe: ["N", "E", "S", "W"]},
  maelstromCount: 0,
  hasMeteor: false,
  fireballCount: 0,
  meteorain: Null.null,
  stretch: Null.null,
  tethers: [],
  calledTether: false,
  calledBait: false,
  hasAtomic: false,
  heartbreakerCount: 0,
  heartbreakerKnown: false,
}

type options = {majesticMeteowrathTetherDir: string, twoWayFireballBaitDir: string}
type configuration = {options: options}
type job = {kind: string, definition: option<dict<unit>>}
type player = {
  id: option<string>,
  matches: string => bool,
  isRole: string => bool,
  job: unit => job,
}
type world = {
  player: player,
  actor: option<string> => PositionEvidence.actor,
  actorPosition: ActorPositionEvidence.read,
  combatStart: unit => option<PositionEvidence.combatStart>,
}
external evidenceWorld: world => PositionEvidence.world = "%identity"

type event = {
  id: string,
  abilityId: string,
  param1: string,
  x: float,
  y: float,
  heading: float,
  targetId: string,
  sourceId: string,
  location: string,
  castTimeMs: float,
}
type context = {event: event, state: state, world: world, nowMs: float, context: configuration}
type guidance = {id: string, expiresAtMs: float}
type guidedContext = {
  ...context,
  capture: guidance,
  query: option<PositionQueryFields.outcome>,
}
let hasTether = (state: state, player: player) =>
  player.id->Option.mapOr(false, id => state.tethers->Array.includes(id))

let direction8 = CompassGeometry.direction8
let rotate8 = CompassGeometry.rotate8

let latestPosition = (world: world, id) => {
  let sample = world.actorPosition(id, {maxAgeMs: 30000.0})
  ActorPositionEvidence.kind(sample) == "available"
    ? Some(ActorPositionEvidence.observation(sample).event)
    : None
}

let bearingFromCenter = (position: ActorPositionEvidence.position) =>
  CompassGeometry.bearingRadians({x: 100.0, y: 100.0}, {x: position.x, y: position.y})
