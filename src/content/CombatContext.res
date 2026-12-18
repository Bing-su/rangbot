module Compass = CompassGeometry
module Evidence = PositionEvidence

type player = {
  id: option<string>,
  matches: string => bool,
  role: unit => option<string>,
  isRole: string => bool,
  isJob: string => bool,
  hasCapability: string => bool,
}
type actor = {
  ...Evidence.actor,
  role: unit => option<string>,
}
type member = {id: string, name: Null.t<string>, job: option<string>, inParty: bool}
type rosterEvent = {party: array<member>}
type roster = {event: rosterEvent}
type membership = {partyCount: int, members: array<string>}
type world = {
  player: player,
  actor: option<string> => actor,
  actorPosition: ActorPositionEvidence.read,
  partyRoster: unit => option<roster>,
  partyMembership: unit => option<membership>,
  combatStart: unit => option<Evidence.combatStart>,
}
external positionWorld: world => Evidence.world = "%identity"

type snapshot = {x: Compass.logCoordinate, y: Compass.logCoordinate, heading: Compass.logCoordinate}
type event = {
  ...ActionExecutions.fields,
  id: string,
  source: string,
  target: string,
  targetId: string,
  timestamp: float,
  castTimeMs: float,
  durationMs: float,
  effectId: string,
  count: string,
  markerId: string,
  location: string,
  flags: string,
  npcNameId: string,
  npcBaseId: string,
  x: Compass.logCoordinate,
  y: Compass.logCoordinate,
  heading: Compass.logCoordinate,
  sourceSnapshot: snapshot,
  targetSnapshot: snapshot,
}
type input<'state> = {state: 'state, world: world, event: event, nowMs: float}
type query<'state, 'capture> = {
  ...input<'state>,
  capture: 'capture,
  query: option<PositionQueryFields.outcome>,
}
external executionFields: event => ActionExecutions.fields = "%identity"
let executionKey = event => event->executionFields->ActionExecutions.actionExecutionKey
let isYou = ({world, event}: input<'state>) => world.player.matches(event.targetId)
let targetName = event => event.target == "" ? "???" : event.target

let point = (x, y): option<Compass.point> =>
  switch (x, y) {
  | (Compass.Measured(x), Compass.Measured(y)) => Some({x, y})
  | _ => None
  }

let collect = (entries, key, value) => {
  let next = entries->Dict.copy
  next->Dict.set(key, value)
  next
}
let remove = (entries, key) => {
  let next = entries->Dict.copy
  next->Dict.delete(key)
  next
}

let direction4 = CompassGeometry.direction4
let direction8 = CompassGeometry.direction8

@val external parseInt: (string, int) => float = "parseInt"
@val @scope("Number") external finite: float => bool = "isFinite"

type jobContext = {world: world}

let shouldWarnForPhysicalTankBuster = ({world: {player}}: jobContext) =>
  player.isRole("tank") ||
  player.isRole("healer") ||
  player.hasCapability("feint") ||
  player.isJob("BLU")
