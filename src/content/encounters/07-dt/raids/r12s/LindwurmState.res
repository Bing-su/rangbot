module Doorboss = LindwurmDoorbossModel
module Flesh = LindwurmFleshModel
module Idyllic = LindwurmIdyllicModel
module Mana = LindwurmManaModel
module Replication = LindwurmReplicationModel
module FirstReplication = LindwurmReplicationOneModel

type phase =
  | @as("doorboss") Doorboss
  | @as("curtainCall") CurtainCall
  | @as("slaughtershed") Slaughtershed
  | @as("replication1") Replication1
  | @as("replication2") Replication2
  | @as("reenactment1") Reenactment1
  | @as("idyllic") Idyllic
  | @as("reenactment2") Reenactment2

type dodge =
  | @as("left") Left
  | @as("right") Right
  | @as("knockbackNE") KnockbackNE
  | @as("knockbackNW") KnockbackNW
external dodgeKey: dodge => string = "%identity"

type mutation = | @as("alpha") Alpha | @as("beta") Beta
external mutationKey: mutation => string = "%identity"

type replicationState = {
  collection: Replication.replicationCollection,
  plan: Null.t<Replication.replicationPlan>,
  initialAnnounced: bool,
  assignmentAnnounced: bool,
  followupStarted: bool,
  bossId: Null.t<string>,
}

type state = {
  phase: phase,
  towerAssignment: Null.t<LindwurmEntrance.towerAssignment>,
  hasRot: Null.t<bool>,
  doorboss: Doorboss.doorbossState,
  flesh: Flesh.fleshState,
  slaughterDodge: Null.t<dodge>,
  replicationCounter: Null.t<int>,
  replication1: FirstReplication.replicationOne,
  mutation: Null.t<mutation>,
  mana: Mana.manaState,
  meteor: R12sMeteor.state,
  idyllic: Idyllic.idyllicState,
  replication2: replicationState,
}

let phaseOrder = [
  Doorboss,
  CurtainCall,
  Slaughtershed,
  Replication1,
  Replication2,
  Reenactment1,
  Idyllic,
  Reenactment2,
]
let advancePhase = (state, phase) =>
  if phaseOrder->Array.indexOf(phase) <= phaseOrder->Array.indexOf(state.phase) {
    state
  } else {
    let replicationCounter = switch phase {
    | Replication1 => Null.make(1)
    | Idyllic | Reenactment2 => Null.null
    | _ => state.replicationCounter
    }
    {
      ...state,
      phase,
      replicationCounter,
      slaughterDodge: state.phase == Slaughtershed ? Null.null : state.slaughterDodge,
    }
  }

let initialReplication = () => {
  collection: Replication.emptyReplication(),
  plan: Null.null,
  initialAnnounced: false,
  assignmentAnnounced: false,
  followupStarted: false,
  bossId: Null.null,
}

let initialState = () => {
  phase: Doorboss,
  towerAssignment: Null.null,
  hasRot: Null.null,
  doorboss: Doorboss.initialDoorboss(),
  flesh: Flesh.initialFlesh(),
  slaughterDodge: Null.null,
  replicationCounter: Null.null,
  replication1: FirstReplication.initialReplicationOne(),
  mutation: Null.null,
  mana: Mana.initialMana(),
  meteor: R12sMeteor.initialMeteor(),
  idyllic: Idyllic.initialIdyllic(),
  replication2: initialReplication(),
}

type role = RaidTrigger.role
type player = {
  id: option<string>,
  matches: string => bool,
  role: unit => option<role>,
  hasCapability: string => bool,
}
type actor = {...PositionEvidence.actor, role: unit => option<role>}
type rosterMember = {id: string}
type rosterEvent = {party: array<rosterMember>}
type roster = {event: rosterEvent}
type membership = {partyCount: int, members: array<string>}
type world = {
  player: player,
  actor: option<string> => actor,
  actorPosition: ActorPositionEvidence.read,
  combatStart: unit => option<PositionEvidence.combatStart>,
  partyRoster: unit => option<roster>,
  partyMembership: unit => option<membership>,
}

let actorId = (world: world, id) => world.actor(Some(id)).id
let roleGroup = (world: world, targetId) =>
  switch (world.player.role(), world.actor(Some(targetId)).role()) {
  | (Some(player), Some(target)) => Some((player == Dps) == (target == Dps))
  | _ => None
  }

let completeParty = (world: world) => {
  let candidates = switch world.partyRoster() {
  | Some({event: {party}}) if party->Array.length == 8 => party->Array.map(member => member.id)
  | _ =>
    switch world.partyMembership() {
    | Some({partyCount: 8, members}) if members->Array.length == 8 => members
    | _ => []
    }
  }
  let ids = candidates->Array.filterMap(actorId(world, _))
  ids->Set.fromArray->Set.size == 8 ? Some(ids) : None
}

type options = {
  curtainCallStrat: string,
  uptimeKnockbackStrat: bool,
  replication2Strategy: Replication.strategy,
  replication4Strategy: string,
  portentStrategy: string,
}
type configuration = {options: options}
type snapshot = {x: CompassGeometry.logCoordinate, y: CompassGeometry.logCoordinate}
type event = {
  ...MemoryFields.event,
  abilityId: string,
  id: string,
  targetId: string,
  target: string,
  sourceId: string,
  source: string,
  count: string,
  effectId: string,
  markerId: string,
  npcBaseId: string,
  x: CompassGeometry.logCoordinate,
  y: CompassGeometry.logCoordinate,
  heading: CompassGeometry.logCoordinate,
  durationMs: float,
  castTimeMs: float,
  sourceSnapshot: snapshot,
  targetSnapshot: snapshot,
}
type context = {event: event, state: state, world: world, nowMs: float, context: configuration}
type local<'state> = {...context, localState: 'state}
type queried<'capture> = {...context, capture: 'capture, query: option<PositionQueryFields.outcome>}
type guidance = {id: string, expiresAtMs: float}

let point = (x, y): option<CompassGeometry.point> =>
  switch (x, y) {
  | (CompassGeometry.Measured(x), CompassGeometry.Measured(y)) => Some({x, y})
  | _ => None
  }

let isYou = ({event, world}: context) => world.player.matches(event.targetId)
let isDoorboss = ({state}: context) => state.phase == Doorboss
let isCurtain = ({state}: context) => state.phase == CurtainCall
let isIdyllic = ({state}: context) => state.phase == Idyllic
let abilityInstance = (event: event) => event.abilityId
let captureGuidance = (id, nowMs, durationMs): guidance => {
  id: id ++ ":" ++ Float.toString(nowMs),
  expiresAtMs: nowMs +. durationMs,
}

external raidTrigger: RaidTrigger.trigger<
  world,
  EncounterDefinition.authoredAlert,
> => EncounterDefinition.trigger = "%identity"
