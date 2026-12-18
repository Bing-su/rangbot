module Input = CombatContext
module Evidence = PositionEvidence

type status = {target: string, targetId: string, effectId: string, durationMs: float}
type group =
  | @as("melee") Melee
  | @as("role") Role
  | @as("partner") Partner
  | @as("stack") Stack
  | @as("spread") Spread
external groupKey: group => string = "%identity"
type range = | @as("in") In | @as("out") Out
external rangeKey: range => string = "%identity"
type stackOrder =
  | @as("meleeRolesPartners") MeleeRolesPartners | @as("rolesPartners") RolesPartners
type partyMember = {id: string, name: string}
type placedActor = {id: string, x: float, y: float}
type vortex = {range: range, firstImpactId: string}
type wailing = {
  round: int,
  effects: array<status>,
  first: Null.t<group>,
  second: Null.t<group>,
  vortex: Null.t<vortex>,
}
type color = | @as("blue") Blue | @as("orange") Orange
external colorKey: color => string = "%identity"
type tower = {blue?: status, orange?: status}
type rotation = {direction: string, color: string}
type marker = {id: string, direction: string}
type tether = {sourceId: string, targetId: string, target: string}
type ghostTask = | @as("spread") Spread | @as("tower") Tower
external ghostKey: ghostTask => string = "%identity"
type sparks = {round: int, effects: array<status>, second: Null.t<group>}
type openingKind = | @as("fleeting") Fleeting | @as("double") Double
type opening = {kind: openingKind, expiresAtMs: float}
type axis = | @as("x") X | @as("y") Y
type shadow = {
  opening: Null.t<opening>,
  tethers: array<tether>,
  directions: array<marker>,
  accursedEdge: Null.t<CompassGeometry.point>,
  axis: Null.t<axis>,
  soldiers: bool,
}
type state = {
  yukiAttacked: bool,
  smokeaters: int,
  smokeaterAction: Null.t<string>,
  rairin: array<placedActor>,
  wailing: wailing,
  thralls: array<Null.t<Evidence.reference>>,
  reisho: int,
  ghosts: array<partyMember>,
  ghostTask: Null.t<ghostTask>,
  sparks: sparks,
  towers: array<tower>,
  towerStep: int,
  rousingCastEndsMs: Null.t<float>,
  malformed: array<status>,
  personalTowers: array<string>,
  kasumi: array<rotation>,
  kasumiFollowups: Null.t<(rotation, rotation)>,
  fireLines: array<string>,
  invocation: array<status>,
  invocationAnnounced: bool,
  invocationFollowup: Null.t<group>,
  shadow: shadow,
}

let emptyWailing = (round): wailing => {
  round,
  effects: [],
  first: Null.null,
  second: Null.null,
  vortex: Null.null,
}
let initialState = (): state => {
  yukiAttacked: false,
  smokeaters: 0,
  smokeaterAction: Null.null,
  rairin: [],
  wailing: emptyWailing(0),
  thralls: [],
  reisho: 0,
  ghosts: [],
  ghostTask: Null.null,
  sparks: {round: 0, effects: [], second: Null.null},
  towers: [{}, {}, {}, {}],
  towerStep: 0,
  rousingCastEndsMs: Null.null,
  malformed: [],
  personalTowers: [],
  kasumi: [],
  kasumiFollowups: Null.null,
  fireLines: [],
  invocation: [],
  invocationAnnounced: false,
  invocationFollowup: Null.null,
  shadow: {
    opening: Null.null,
    tethers: [],
    directions: [],
    accursedEdge: Null.null,
    axis: Null.null,
    soldiers: false,
  },
}

type options = {stackOrder: stackOrder}
type configuration = {options: options}
type context = {...Input.input<state>, context: configuration}
type query = {...context, query: option<PositionQueryFields.outcome>}
external basic: context => Input.input<state> = "%identity"
let isYou = context => Input.isYou(context->basic)
