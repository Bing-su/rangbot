module Input = CombatContext
module Compass = CompassGeometry

type direction = string
type direction16 = string
type ordered<'a> = array<'a>
type platform = N | S
type statueCorner = | @as("frontRight") FrontRight | @as("backLeft") BackLeft
type cometeor = | @as("out") Out | @as("inKnockback") InKnockback
type tabletNpc = | @as("meteor") Meteor | @as("statue") Statue
type tabletSpawn = {x: float, y: float, atMs: float, npc: tabletNpc}
type tablet = {
  chisel: dict<string>,
  rotation: Null.t<float>,
  frontAtRotation: bool,
  cometeorAt: Null.t<float>,
  cometeor: Null.t<cometeor>,
  cometTargets: dict<platform>,
  meteorApplication: Null.t<float>,
  meteorSide: Null.t<platform>,
  statueSummonAt: Null.t<float>,
  statueCorner: Null.t<statueCorner>,
  towers: Null.t<platform>,
  npcs: dict<tabletSpawn>,
}
let initialTablet = () => {
  chisel: dict{},
  rotation: Null.null,
  frontAtRotation: false,
  cometeorAt: Null.null,
  cometeor: Null.null,
  cometTargets: dict{},
  meteorApplication: Null.null,
  meteorSide: Null.null,
  statueSummonAt: Null.null,
  statueCorner: Null.null,
  towers: Null.null,
  npcs: dict{},
}
external platformKey: platform => string = "%identity"
external statueKey: statueCorner => string = "%identity"
external cometeorKey: cometeor => string = "%identity"

type clock = | @as("clockwise") Clockwise | @as("counterclockwise") Counterclockwise
type axis = | @as("northSouth") NorthSouth | @as("eastWest") EastWest
type side = E | W
external clockKey: clock => string = "%identity"
external axisKey: axis => string = "%identity"
external sideKey: side => string = "%identity"
type cross = {x: float, y: float, atMs: float}
type dive = {startedAt: float, direction: Null.t<direction>}
type marble = {
  rain: Null.t<int>,
  blizzards: int,
  side: Null.t<side>,
  crossAxis: Null.t<axis>,
  clock: Null.t<clock>,
  crossSpawns: dict<cross>,
  queriedCrosses: array<Compass.point>,
  dive: Null.t<dive>,
  wickedWater: bool,
  tankbusterActive: bool,
  delugeTargets: array<string>,
}
let initialMarble = () => {
  rain: Null.null,
  blizzards: 0,
  side: Null.null,
  crossAxis: Null.null,
  clock: Null.null,
  crossSpawns: dict{},
  queriedCrosses: [],
  dive: Null.null,
  wickedWater: false,
  tankbusterActive: false,
  delugeTargets: [],
}
let marbleDragon = "Marble Dragon"
let marbleCenter: Compass.point = {x: -337.0, y: 157.0}
let starsCenter: Compass.point = {x: -800.0, y: 360.0}
let starsTrio = ["Phobos", "Nereid", "Triton"]

type color = | @as("red") Red | @as("blue") Blue
external colorKey: color => string = "%identity"
type stackEvidence = {stacks: float, observedAt: float}
type patterns = {red: array<direction>, blue: array<direction>}
type damage = {baseline: Null.t<stackEvidence>, colors: array<color>}
type ooze = {
  initial: bool,
  status: Null.t<stackEvidence>,
  patterns: patterns,
  tellActions: array<string>,
  round: Null.t<int>,
  damage: Null.t<damage>,
}
let initialOoze = () => {
  initial: true,
  status: Null.null,
  patterns: {red: [], blue: []},
  tellActions: [],
  round: Null.null,
  damage: Null.null,
}
type target = {id: string, name: string}
type volley = | @as("slice") Slice | @as("combined") Combined
type starTargets = {volley: volley, slice: array<target>, fire: dict<target>}
type snowball = {source: string, target: string}
type positioned = {x: float, y: float, actorId: string}
type vengeful = {atMs: float, first: Null.t<positioned>}
let initialTargets = () => {volley: Slice, slice: [], fire: dict{}}

type runeSize = | @as("big") Big | @as("small") Small
external sizeKey: runeSize => string = "%identity"
type rune = {
  startedAtMs: float,
  firstPrey: Null.t<runeSize>,
  secondPrey: Null.t<runeSize>,
  firstBig: Null.t<target>,
  firstSmall: array<target>,
  secondBig: Null.t<target>,
  secondSmall: array<target>,
  anticipatedLanceblow: bool,
  firstSmallHitAtMs: Null.t<float>,
  localSmallHit: bool,
  followupShown: bool,
}
type lancelight = {pulses: int, holyIvHits: int}
let initialLancelight = () => {pulses: 0, holyIvHits: 0}
type bridge = | @as("north") North | @as("south") South
external bridgeKey: bridge => string = "%identity"
type bridgeIdols = {north: array<string>, south: array<string>}
let emptyIdols = () => {north: [], south: []}
type wedge = | @as("cardinals") Cardinals | @as("intercards") Intercards | @as("unknown") Unknown
external wedgeKey: wedge => string = "%identity"
type state = {
  tablet: tablet,
  marble: marble,
  rune: Null.t<rune>,
  lancelight: lancelight,
  ooze: ooze,
  starTargets: starTargets,
  starsSnowballs: array<snowball>,
  vengeful: Null.t<vengeful>,
  bridgeIdols: bridgeIdols,
  sisyphusWedge: wedge,
}
let initialState = (): state => {
  tablet: initialTablet(),
  marble: initialMarble(),
  rune: Null.null,
  lancelight: initialLancelight(),
  ooze: initialOoze(),
  starTargets: initialTargets(),
  starsSnowballs: [],
  vengeful: Null.null,
  bridgeIdols: emptyIdols(),
  sisyphusWedge: Unknown,
}

type options = {
  demonTabletRotation: string,
  deadStarsVengefulDirection: string,
  imitationRainStrategy: string,
  magitaurDaggers: string,
}
type configuration = {options: options}
type event = {...Input.event, ...MemoryFields.event, change: string}
type context = {
  event: event,
  state: state,
  world: Input.world,
  context: configuration,
  nowMs: float,
  query: option<PositionQueryFields.outcome>,
}
type captured<'capture> = {...context, capture: 'capture}
external phantomWorld: Input.world => PhantomJob.world = "%identity"
let phantomJob = world => PhantomJob.currentPhantomJob({world: phantomWorld(world)})->Null.toOption
let actor = (world: Input.world, id) => world.actor(id)
let you = ({event, world}: context) => world.player.matches(event.targetId)
external executionFields: event => ActionExecutions.fields = "%identity"
let executionKey = event => event->executionFields->ActionExecutions.actionExecutionKey
external asMemory: event => MemoryFields.event = "%identity"

let direction8: float => direction = CompassGeometry.direction8
let direction16: float => direction16 = CompassGeometry.direction16
let rotate8: (direction, float) => direction = CompassGeometry.rotate8
let rotate16: (direction16, float) => direction16 = CompassGeometry.rotate16
let intercardinals: array<direction> = CompassGeometry.intercardinals
let directions16: array<direction16> = CompassGeometry.directions16
let isCardinal: direction => bool = CompassGeometry.isCardinal
