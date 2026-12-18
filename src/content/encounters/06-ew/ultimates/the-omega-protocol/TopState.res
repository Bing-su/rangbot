module Input = CombatContext
module Compass = CompassGeometry

type phase =
  | @as("p1") P1
  | @as("p2") P2
  | @as("p3") P3
  | @as("p4") P4
  | @as("delta") Delta
  | @as("sigma") Sigma
  | @as("omega") Omega
  | @as("p6") P6
type target = {id: string, name: string}
type orderedTarget = {...target, order: int}
type beetle = {
  inLine: dict<orderedTarget>,
  blaster: int,
  blasterAction: Null.t<string>,
  missile: int,
  solarRay: array<string>,
}
let initialBeetle = (): beetle => {
  inLine: dict{},
  blaster: 0,
  blasterAction: Null.null,
  missile: 0,
  solarRay: [],
}

type glitch = | @as("mid") Mid | @as("remote") Remote
type symbol =
  | @as("circle") Circle | @as("triangle") Triangle | @as("square") Square | @as("cross") Cross
type markedTarget = {...target, symbol: symbol}
type cloneKind = | @as("male") Male | @as("female") Female
type synergyClone = {kind: cloneKind, weapon: Null.t<float>}
type partySynergy = {
  glitch: Null.t<glitch>,
  partners: dict<markedTarget>,
  stack: array<target>,
  clones: dict<synergyClone>,
}
let initialPartySynergy = (): partySynergy => {
  glitch: Null.null,
  partners: dict{},
  stack: [],
  clones: dict{},
}

type rotColor = | @as("red") Red | @as("blue") Blue
type cannon = | @as("spread") Spread | @as("stack") Stack
type regression = | @as("local") Local | @as("remote") Remote
type helloWorld = {
  cannonFodder: dict<cannon>,
  defamationTargets: array<string>,
  smellRot: dict<rotColor>,
  defamationColor: Null.t<rotColor>,
  bugRot: dict<rotColor>,
  tether: dict<regression>,
  latentDefect: int,
  brokenPatches: int,
  monitors: array<target>,
  cannonStacks: array<target>,
}
let initialHelloWorld = (): helloWorld => {
  cannonFodder: dict{},
  defamationTargets: [],
  smellRot: dict{},
  defamationColor: Null.null,
  bugRot: dict{},
  tether: dict{},
  latentDefect: 0,
  brokenPatches: 0,
  monitors: [],
  cannonStacks: [],
}

type trio = | @as("near") Near | @as("distant") Distant
type deltaTether = | @as("green") Green | @as("blue") Blue
type dodge = {distance: string, direction: string}
type dodgePair = {first: dodge, second: dodge, rotation: string}
type clone = {kind: cloneKind, position: Null.t<Compass.point>}
type armedClone = {kind: cloneKind, position: Compass.point, inside: bool}
type clonePair = {male: armedClone, female: armedClone}
type clonePairs = (Null.t<clonePair>, Null.t<clonePair>)
type dynamis = {
  deltaTethers: dict<deltaTether>,
  trio: dict<trio>,
  omegaTetherSeen: bool,
  weapons: dict<float>,
  clones: dict<clone>,
  clonePairs: Null.t<clonePairs>,
  dodges: Null.t<dodgePair>,
}
let initialDynamis = (): dynamis => {
  deltaTethers: dict{},
  trio: dict{},
  omegaTetherSeen: false,
  weapons: dict{},
  clones: dict{},
  clonePairs: Null.null,
  dodges: Null.null,
}

type flareCasts = {atMs: float, casters: array<string>}
type alphaOmega = {
  arrowCasters: array<string>,
  lastArrowCastMs: Null.t<float>,
  arrowInsideFirst: Null.t<bool>,
  nextArrowDodge: int,
  latestFlareCasts: Null.t<flareCasts>,
}
let initialAlphaOmega = (): alphaOmega => {
  arrowCasters: [],
  lastArrowCastMs: Null.null,
  arrowInsideFirst: Null.null,
  nextArrowDodge: 0,
  latestFlareCasts: Null.null,
}

type state = {
  phase: phase,
  markerOffset: Null.t<float>,
  beetle: beetle,
  partySynergy: partySynergy,
  helloWorld: helloWorld,
  dynamis: dynamis,
  alphaOmega: alphaOmega,
}
let initialState = (): state => {
  phase: P1,
  markerOffset: Null.null,
  beetle: initialBeetle(),
  partySynergy: initialPartySynergy(),
  helloWorld: initialHelloWorld(),
  dynamis: initialDynamis(),
  alphaOmega: initialAlphaOmega(),
}

let omega = "Omega"
let omegaM = "Omega-M"
let omegaF = "Omega-F"
let alphaOmega = "Alpha Omega"
let center: Compass.point = {x: 100.0, y: 100.0}

type event = {...Input.event, ...MemoryFields.event, change: string, targetIndex: string}
type options = {staffSwordDodge: string}
type configuration = {options: options}
type context = {
  event: event,
  state: state,
  world: Input.world,
  nowMs: float,
  query: option<PositionQueryFields.outcome>,
  context: configuration,
}

let markerNumber = ({event, state}: context) =>
  Input.parseInt(event.markerId, 16) -. state.markerOffset->Null.toOption->Option.getOr(0.0)
@send external toHex: (float, @as(16) _) => string = "toString"
let markerId = context => markerNumber(context)->toHex->String.toUpperCase->String.padStart(4, "0")

let isYou = ({event, world}: context) => world.player.matches(event.targetId)
let target = (event: event): target => {id: event.targetId, name: event.target}
let uniqueTarget = (targets: array<target>, current: target) =>
  targets->Array.filter(target => target.id != current.id)->Array.concat([current])
let sortedTargets = (targets: array<target>) =>
  targets->Array.toSorted((left, right) => String.compare(left.name, right.name))
let addUnique = (entries, entry) =>
  entries->Array.includes(entry) ? entries : entries->Array.concat([entry])

external asMemory: event => MemoryFields.event = "%identity"
external executionFields: event => ActionExecutions.fields = "%identity"
let executionKey = event => ActionExecutions.actionExecutionKey(executionFields(event))
let cloneKind = npc =>
  switch npc {
  | Some("3D69") => Some(Male)
  | Some("3D6A") => Some(Female)
  | _ => None
  }
