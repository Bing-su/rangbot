module Input = CombatContext
module Compass = CompassGeometry

type phase = | @as("p1") P1 | @as("p2") P2 | @as("p3") P3 | @as("p4") P4 | @as("p5") P5
type imageTether =
  | @as("pulse") Pulse
  | @as("gravitas") Gravitas
  | @as("vitrophyre") Vitrophyre
  | @as("indulgent") Indulgent
  | @as("idyllic") Idyllic
  | @as("unknown") Unknown
type trapWave = | @as("first") First | @as("second") Second | @as("third") Third
type magicElement = | @as("fire") Fire | @as("ice") Ice | @as("thunder") Thunder
let magicKey = (value: magicElement) => (value :> string)
type towerKind =
  | @as("blue") Blue
  | @as("purple") Purple
  | @as("yellow") Yellow
  | @as("eye") Eye
  | @as("fakeEye") FakeEye
type arrow = | @as("up") Up | @as("down") Down | @as("right") Right | @as("left") Left
let arrowKey = (value: arrow) => (value :> string)
type element = | @as("fire") Fire | @as("water") Water
let elementKey = (value: element) => (value :> string)
type wind = | @as("head") Head | @as("tail") Tail
let windKey = (value: wind) => (value :> string)
type hero = | @as("chaos") Chaos | @as("exdeath") Exdeath
let heroKey = (value: hero) => (value :> string)
type bowelsPlayer = {element: element, name: string}
type bowels = {
  hero: Null.t<hero>,
  wind: Null.t<wind>,
  afterShockwave: bool,
  players: dict<bowelsPlayer>,
  durations: dict<float>,
  directions: dict<string>,
}
type line = {number: int, name: string}
type accretion = {lines: dict<line>, active: dict<string>, observedTargets: array<string>}
type spin = | @as("clockwise") Clockwise | @as("counterclockwise") Counterclockwise
let spinKey = (value: spin) => (value :> string)
type blaster = {jumpSeen: bool, first: Null.t<string>, rotation: Null.t<spin>}
type actorReference = Null.t<PositionEvidence.reference>
type holePosition = {actor: PositionEvidence.reference, direction: string}
type blackHoles = {
  nextRound: Null.t<int>,
  openingCastSeen: bool,
  announced: int,
  positions: dict<holePosition>,
  tethers: dict<int>,
  kefka: actorReference,
  kefkaSide: Null.t<string>,
  whiteHoleAnnounced: bool,
}

type crossSet = | @as("first") First | @as("third") Third
let setKey = (value: crossSet) => (value :> string)
type crossDuration = | @as("short") Short | @as("long") Long
type crossPersonal = {
  shriek?: bool,
  fork?: crossDuration,
  water?: crossDuration,
  bomb?: crossDuration,
}
type personal = {first: crossPersonal, third: crossPersonal}
type shrieks = {first: dict<string>, third: dict<string>}
type truthSample = {atMs: float, real: bool}
type manaCharge = {real: bool, observedAtMs: float}
type mana = {started: bool, releasedAfterMs: Null.t<float>, charged: dict<manaCharge>}
type wound = | @as("purple") Purple | @as("blue") Blue
let woundKey = (value: wound) => (value :> string)
type deathOrField = | @as("death") Death | @as("field") Field
type grandCross = {
  openedAtMs: Null.t<float>,
  truth: dict<bool>,
  recentNeo: Null.t<truthSample>,
  recentChaos: Null.t<truthSample>,
  personal: personal,
  shrieks: shrieks,
  wound: Null.t<wound>,
  deathOrField: Null.t<deathOrField>,
  woundAnnounced: bool,
  elements: dict<bool>,
  mana: mana,
}
type pathMarker = | @as("stack") Stack | @as("cone") Cone | @as("spread") Spread
let markerKey = (value: pathMarker) => (value :> string)
type pathMark = {marker: pathMarker, name: string}
type pathOfLight = {
  nextRound: Null.t<int>,
  marks: dict<pathMark>,
  firstMarks: array<string>,
  secondMarks: array<string>,
}
type fireMarker = | @as("spread") Spread | @as("stack") Stack
let fireMarkerKey = (value: fireMarker) => (value :> string)
type magic = {tells: dict<bool>, tellTimes: dict<float>, fireMarker: Null.t<fireMarker>}
let initialMagic = (): magic => {tells: dict{}, tellTimes: dict{}, fireMarker: Null.null}
let hasOnlyIceTell = (magic: magic) =>
  magic.tells->Dict.has("ice") &&
  !(magic.tells->Dict.has("fire")) &&
  !(magic.tells->Dict.has("thunder"))

type portents = {first?: arrow, second?: arrow}
type knockDown = {
  target: Null.t<string>,
  firstPuddleSeen: bool,
  secondStack: bool,
  blizzardStarted: bool,
}
type facing = | @as("east") East | @as("west") West
let facingKey = (value: facing) => (value :> string)
type trines = {startedAtMs: Null.t<float>, first: dict<string>, facing: Null.t<facing>}
type gaze = | @as("away") Away | @as("towards") Towards
let gazeKey = (value: gaze) => (value :> string)
type towers = {
  actors: dict<towerKind>,
  highestId: Null.t<float>,
  pulseAtMs: Null.t<float>,
  cannonWarningDone: bool,
  gaze: Null.t<gaze>,
}
type placement = {actor: PositionEvidence.reference, x: float}
type image = {
  count: int,
  tether: Null.t<imageTether>,
  placements: dict<placement>,
  cannonTargets: array<string>,
}
type trapTarget = {name: string, wave: trapWave}

type state = {
  phase: phase,
  magic: magic,
  portents: portents,
  bowels: bowels,
  accretion: accretion,
  blaster: blaster,
  blackHoles: blackHoles,
  grandCross: grandCross,
  knockDown: knockDown,
  path: pathOfLight,
  trines: trines,
  towers: towers,
  image: image,
  traps: dict<trapTarget>,
}
let initialState = (): state => {
  phase: P1,
  magic: initialMagic(),
  image: {count: 0, tether: Null.null, placements: dict{}, cannonTargets: []},
  portents: {},
  grandCross: {
    openedAtMs: Null.null,
    truth: dict{},
    recentNeo: Null.null,
    recentChaos: Null.null,
    personal: {first: {}, third: {}},
    shrieks: {first: dict{}, third: dict{}},
    wound: Null.null,
    deathOrField: Null.null,
    woundAnnounced: false,
    elements: dict{},
    mana: {started: false, releasedAfterMs: Null.null, charged: dict{}},
  },
  accretion: {lines: dict{}, active: dict{}, observedTargets: []},
  blaster: {jumpSeen: false, first: Null.null, rotation: Null.null},
  knockDown: {
    target: Null.null,
    firstPuddleSeen: false,
    secondStack: false,
    blizzardStarted: false,
  },
  blackHoles: {
    nextRound: Null.null,
    openingCastSeen: false,
    announced: 0,
    positions: dict{},
    tethers: dict{},
    kefka: Null.null,
    kefkaSide: Null.null,
    whiteHoleAnnounced: false,
  },
  bowels: {
    hero: Null.null,
    wind: Null.null,
    afterShockwave: false,
    players: dict{},
    durations: dict{},
    directions: dict{},
  },
  path: {nextRound: Null.null, marks: dict{}, firstMarks: [], secondMarks: []},
  trines: {startedAtMs: Null.null, first: dict{}, facing: Null.null},
  towers: {
    actors: dict{},
    highestId: Null.null,
    pulseAtMs: Null.null,
    cannonWarningDone: false,
    gaze: Null.null,
  },
  traps: dict{},
}

type options = {
  teleportent: string,
  forsaken: string,
  boa: string,
  accretion: string,
  blackHole: string,
  blackHoleTether: string,
}
type configuration = {options: options}
type event = {...Input.event, ...MemoryFields.event, change: string, data0: string, data: string}
type context = {
  event: event,
  state: state,
  world: Input.world,
  nowMs: float,
  query: option<PositionQueryFields.outcome>,
  context: configuration,
}
type captured<'capture> = {...context, capture: 'capture}
let isYou = ({event, world}: context) => world.player.matches(event.targetId)
let playerEntry = (world: Input.world, entries) =>
  world.player.id->Option.flatMap(id => entries->Dict.get(id))

let memory = (event: event) => (event :> MemoryFields.event)
let isCategory = (player: Input.player, category) => player.isCategory(category)
let center: Compass.point = {x: 100.0, y: 100.0}
let directions8 = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
let cardinals = ["N", "E", "S", "W"]
let octant = point => Compass.bearingRadians(center, point)->Option.map(Input.direction8)
let direction16 = CompassGeometry.direction16
let rotate8 = CompassGeometry.rotate8
let rotate16 = CompassGeometry.rotate16
let isCardinal = CompassGeometry.isCardinal
let addUnique = (items, item) => items->Array.includes(item) ? items : items->Array.concat([item])
