module Evidence = PositionEvidence
module Compass = CompassGeometry

type motion = | @as("impact") Impact | @as("crush") Crush
let motionLabel = motion =>
  switch motion {
  | Impact => "impact"
  | Crush => "crush"
  }
type clone = | @as("bird") Bird | @as("snake") Snake
type ventKind = | @as("initial") Initial | @as("later") Later
type namedTarget = {id: string, name: string}
type footfall = {direction: string, motion: motion}
type gorgon = {id: string, position: Compass.point}
type snakeTarget = {
  name: string,
  firstOrder?: int,
  firstEffect?: string,
  earlyGaze?: bool,
  secondEffect?: string,
}
type conceptTarget = {name: string, concept?: string, splice?: string}

type state = {
  final: bool,
  conceptual: Null.t<string>,
  clone: Null.t<clone>,
  seenFlare: bool,
  flareHits: ActionTargets.group,
  flareCalled: bool,
  torches: array<Evidence.reference>,
  vents: array<Evidence.reference>,
  ventKind: Null.t<ventKind>,
  footfalls: array<footfall>,
  footfallsKey: Null.t<string>,
  footfallsConcept: Null.t<string>,
  trailblaze: int,
  torchSide: Null.t<string>,
  gorgons: array<gorgon>,
  gorgonWave: int,
  secondSnakes: bool,
  gorgospit: bool,
  snakeTargets: dict<snakeTarget>,
  upliftExecutions: NumberedHits.t,
  seenAlignmentResolution: bool,
  alignmentFollowup: Null.t<string>,
  alignmentTargets: array<namedTarget>,
  inverse: array<string>,
  concepts: dict<conceptTarget>,
  channel: int,
  colors: array<string>,
  fireExecutions: NumberedHits.t,
  tower: Null.t<int>,
  flare: int,
  deformation: array<namedTarget>,
  dominion: bool,
}

type player = {id: option<string>, matches: string => bool, role: unit => option<string>}
type actor = {role: unit => option<string>}
type partyMember = {id: string, name: Null.t<string>, inParty: bool}
type partyEvent = {party: array<partyMember>}
type roster = {event: partyEvent}
type world = {
  player: player,
  actor: string => actor,
  partyRoster: unit => option<roster>,
}

type snapshot = {x?: Compass.logCoordinate, y?: Compass.logCoordinate}
type event = {
  ...ActionTargets.fields,
  id: string,
  target: string,
  npcNameId: string,
  npcBaseId: string,
  effectId: string,
  count: string,
  location: string,
  durationMs: float,
  castTimeMs: float,
  x?: Compass.logCoordinate,
  y?: Compass.logCoordinate,
  targetSnapshot: snapshot,
}
type context = {state: state, event: event, world: world}

let executionKey = (event: event) =>
  ActionExecutions.actionExecutionKey((event :> ActionExecutions.fields))
let personal = ({event, world}: context) => world.player.matches(event.targetId)

let source = "Hephaistos"
let center: Compass.point = {x: 100.0, y: 100.0}
let evidence: Evidence.options = {maxAgeMs: 500.0}
let initialState = (): state => {
  final: false,
  conceptual: Null.null,
  clone: Null.null,
  seenFlare: false,
  flareHits: [],
  flareCalled: false,
  torches: [],
  vents: [],
  ventKind: Null.null,
  footfalls: [],
  footfallsKey: Null.null,
  footfallsConcept: Null.null,
  trailblaze: 0,
  torchSide: Null.null,
  gorgons: [],
  gorgonWave: 0,
  secondSnakes: false,
  gorgospit: false,
  snakeTargets: Dict.make(),
  upliftExecutions: [],
  seenAlignmentResolution: false,
  alignmentFollowup: Null.null,
  alignmentTargets: [],
  inverse: [],
  concepts: Dict.make(),
  channel: 0,
  colors: [],
  fireExecutions: [],
  tower: Null.null,
  flare: 0,
  deformation: [],
  dominion: false,
}
