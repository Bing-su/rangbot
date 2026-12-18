module Geometry = EnuoGeometry

type area = | @as("circle") Circle | @as("donut") Donut
type stack = | @as("healers") Healers | @as("party") Party | @as("unknown") Unknown
type portal = {sourceId: string, direction: Geometry.portal, aoe: area}
type passage = {sourceId: string, atMs: float, x: float, y: float, heading: float, ability: string}
type state = {
  rotation: Geometry.rotation,
  gazeCone: Null.t<Geometry.direction>,
  darkOrbs: array<Geometry.direction>,
  stack: stack,
  portals: array<portal>,
  passages: array<passage>,
  flareTargets: array<string>,
  towers: array<Geometry.direction>,
  cones: array<string>,
}
type context = {state: state}
type cast = {abilityId: string}
type castContext = {state: state, event: cast}
type extra = {sourceId: string, id: string, x: float, y: float, heading: float}
type extraContext = {state: state, event: extra, nowMs: float}
type player = {id: option<string>, matches: string => bool, isRole: string => bool}
type world = {player: player, actorPosition: ActorPositionEvidence.read}
type configured = {options: {gazeOrbStrat: string, addPhaseStrat: string}}
type marker = {targetId: string, markerId: string}
type markerContext = {state: state, event: marker}
type partnerContext = {state: state, event: marker, world: world}

@val external strategyNumber: string => float = "Number"

let initialState = () => {
  rotation: Clockwise,
  gazeCone: Null.null,
  darkOrbs: [],
  stack: Unknown,
  portals: [],
  passages: [],
  flareTargets: [],
  towers: [],
  cones: [],
}

let stackKey = (value: stack) => (value :> string)
