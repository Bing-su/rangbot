module Compass = CompassGeometry
module Evidence = PositionEvidence

let athena = "Athena"
let pallas = "Pallas Athena"

type caloricMember = {name: string, heat: string}
type caloric = {
  round: int,
  beacons: dict<string>,
  group: dict<caloricMember>,
  first: Null.t<string>,
  carrier: Null.t<string>,
  transfers: int,
}
let newCaloric = round => {
  round,
  beacons: Dict.make(),
  group: Dict.make(),
  first: Null.null,
  carrier: Null.null,
  transfers: 0,
}

type gaiaochos = {
  round: int,
  clones: dict<string>,
  geocentrism: Null.t<string>,
  linked: bool,
  targets: array<string>,
}
let newGaiaochos = round => {
  round,
  clones: Dict.make(),
  geocentrism: Null.null,
  linked: false,
  targets: [],
}

type conceptSpot = {column: int, row: int, lean: string}
type classical = {
  round: int,
  pair: Null.t<string>,
  debuff: Null.t<string>,
  board: dict<string>,
  spot: Null.t<conceptSpot>,
}
let newClassical = round => {
  round,
  pair: Null.null,
  debuff: Null.null,
  board: Dict.make(),
  spot: Null.null,
}

type genesisMember = {name: string, role: string}
type genesis = {
  called: bool,
  assignments: dict<genesisMember>,
  tilt: Null.t<string>,
  lastTower: Null.t<string>,
  towers: int,
}
let newGenesis = () => {
  called: false,
  assignments: Dict.make(),
  tilt: Null.null,
  lastTower: Null.null,
  towers: 0,
}

type orb = {id: string, x: float, y: float, effect: string}
type wing = {
  first: Null.t<string>,
  startsAbove: bool,
  second: Null.t<string>,
  third: Null.t<string>,
  casts: array<string>,
}
type twoB = {direction: string, formation: string}
type twoA = {first: string, second: string, formation: string}
type superchain = {
  orbs: array<orb>,
  wing: wing,
  firstTwoB: Null.t<string>,
  secondTwoB: Null.t<twoB>,
  twoA: Null.t<twoA>,
  tiles: array<string>,
}

let newWing = () => {
  first: Null.null,
  startsAbove: false,
  second: Null.null,
  third: Null.null,
  casts: [],
}
let newSuperchain = () => {
  orbs: [],
  wing: newWing(),
  firstTwoB: Null.null,
  secondTwoB: Null.null,
  twoA: Null.null,
  tiles: [],
}

type palladion = {
  number: Null.t<int>,
  candidates: dict<string>,
  order: array<string>,
  jumps: bool,
  hits: int,
}
let newPalladion = () => {
  number: Null.null,
  candidates: Dict.make(),
  order: [],
  jumps: false,
  hits: 0,
}

type tower = {name: string, color: string}
type engrave = {round: int, crystals: dict<string>, towers: dict<tower>, tetherSide: Null.t<string>}
let newEngrave = round => {round, crystals: Dict.make(), towers: Dict.make(), tetherSide: Null.null}

type followup = {action: string, targetCount: int, targetIndices: array<int>, hitFirstTank: bool}
type glaukopis = {id: string, second: Null.t<followup>}
type state = {
  phase: Null.t<string>,
  expectedMarker: Null.t<float>,
  markerOffset: Null.t<float>,
  paradeigma: int,
  glaukopis: Null.t<glaukopis>,
  graspTarget: Null.t<string>,
  gaiaochos: gaiaochos,
  caloric: caloric,
  classical: classical,
  genesis: genesis,
  chain: superchain,
  engrave2: Null.t<string>,
  engrave: engrave,
  palladion: palladion,
}

let initialState = () => {
  phase: Null.null,
  expectedMarker: Null.null,
  markerOffset: Null.null,
  paradeigma: 0,
  glaukopis: Null.null,
  graspTarget: Null.null,
  gaiaochos: newGaiaochos(0),
  caloric: newCaloric(0),
  classical: newClassical(0),
  genesis: newGenesis(),
  chain: newSuperchain(),
  engrave2: Null.null,
  engrave: newEngrave(0),
  palladion: newPalladion(),
}

@val @scope("Number") external parseInt: (string, int) => float = "parseInt"
let markerId = (state: state, raw) =>
  state.markerOffset->Null.toOption->Option.map(offset => parseInt(raw, 16) -. offset)

type snapshot = {x?: Compass.logCoordinate, y?: Compass.logCoordinate}
type event = {
  ...ActionExecutions.fields,
  id: string,
  source: string,
  targetId: string,
  target: string,
  markerId: string,
  effectId: string,
  count: string,
  npcNameId: string,
  npcBaseId: string,
  durationMs: float,
  targetCount: int,
  targetIndex: int,
  x?: Compass.logCoordinate,
  y?: Compass.logCoordinate,
  targetSnapshot: snapshot,
}
type player = {
  matches: option<string> => bool,
  id: option<string>,
  isRole: string => bool,
  isJob: string => bool,
}

type world = {...Evidence.world, player: player}
external evidenceWorld: world => Evidence.world = "%identity"
external executionFields: event => ActionExecutions.fields = "%identity"
let executionKey = event => ActionExecutions.actionExecutionKey(executionFields(event))

type options = {
  engravement1DropTower: string,
  classicalConceptsPairOrder: string,
  classicalConcepts2ActualNoFlip: bool,
  pangenesisFirstTower: string,
}

type configuration = {options: options}
type context = {state: state, event: event, world: world, context: configuration, nowMs: float}
type captured<'capture> = {...context, capture: 'capture, query?: PositionQueryFields.outcome}
let personal = ({world, event}: context) => world.player.matches(Some(event.targetId))
let inPhase = (state: state, phase) => state.phase->Null.toOption == Some(phase)
