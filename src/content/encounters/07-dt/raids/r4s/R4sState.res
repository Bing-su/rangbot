module Evidence = PositionEvidence
module Compass = CompassGeometry

type cleave = {...Evidence.reference, first: bool, side: string}
type twilight = Gathering(array<cleave>) | AwaitingSpecial(string) | Finished
type midnightOpening = {cardinals: bool, adds: string}
type cannon = {...Evidence.reference, color: string}
type sunriseDebuff = {color: string, long: bool}
type sunrise = {
  debuff: Null.t<sunriseDebuff>,
  round: int,
  clone: Null.t<Evidence.reference>,
  towerAxis: Null.t<string>,
  cannons: array<cannon>,
  resolvedAtMs: Null.t<float>,
}
let initialSunrise = () => {
  debuff: Null.null,
  round: 0,
  clone: Null.null,
  towerAxis: Null.null,
  cannons: [],
  resolvedAtMs: Null.null,
}

type tether = {sourceId: string, targetId: string, id: string, time: string}
type swords = {
  sequence: int,
  active: bool,
  firstId: Null.t<float>,
  side: Null.t<string>,
  bossId: string,
  tethers: array<tether>,
  pendingAtMs: Null.t<float>,
}

let swordRound = (~sequence, ~active, ~bossId): swords => {
  sequence,
  active,
  bossId,
  firstId: Null.null,
  side: Null.null,
  tethers: [],
  pendingAtMs: Null.null,
}

type conductionPacket = {sourceId: string, targets: ActionTargets.t}
type mine = {direction: string, hits: int, lastHitMs: Null.t<float>}
type state = {
  sunrise: sunrise,
  swords: swords,
  phase: string,
  sabbathSequence: int,
  mustardHits: ActionTargets.group,
  kindlingHits: ActionTargets.group,
  aetherial: Null.t<string>,
  twilight: twilight,
  midnightFirst: Null.t<midnightOpening>,
  midnightSecond: Null.t<string>,
  streamColor: Null.t<string>,
  streamSide: Null.t<string>,
  seenConductor: bool,
  fieldHits: int,
  conduction: Null.t<array<conductionPacket>>,
  electropeUses: int,
  mines: dict<mine>,
  star: Null.t<string>,
  condenser: Null.t<string>,
  condenserPlayers: dict<EncounterDefinition.EffectReminder.recipient>,
  witchgleamHits: int,
  burstSafe: Null.t<string>,
  forkedLightning: bool,
  seenBasicWitchHunt: bool,
  bait: Null.t<string>,
  sequenceBait: Null.t<string>,
}

let initialState = () => {
  sunrise: initialSunrise(),
  swords: swordRound(~sequence=0, ~active=false, ~bossId=""),
  phase: "door",
  sabbathSequence: 0,
  mustardHits: [],
  kindlingHits: [],
  aetherial: Null.null,
  twilight: Gathering([]),
  midnightFirst: Null.null,
  midnightSecond: Null.null,
  streamColor: Null.null,
  streamSide: Null.null,
  seenConductor: false,
  fieldHits: 0,
  conduction: Null.null,
  electropeUses: 0,
  mines: Dict.make(),
  star: Null.null,
  condenser: Null.null,
  condenserPlayers: Dict.make(),
  witchgleamHits: 0,
  burstSafe: Null.null,
  forkedLightning: false,
  seenBasicWitchHunt: false,
  bait: Null.null,
  sequenceBait: Null.null,
}

type snapshot = {
  x?: Compass.logCoordinate,
  y?: Compass.logCoordinate,
  heading?: Compass.logCoordinate,
}
type partyMember = {id: string, name: Null.t<string>, job: option<string>, inParty: bool}
type party = {party: array<partyMember>}
type roster = {event: party}
type jobDefinition = {combatRole: option<string>}
type job = {kind: string, definition: option<jobDefinition>}
type player = {
  id: option<string>,
  matches: option<string> => bool,
  isRole: string => bool,
  role: unit => option<string>,
  job: unit => job,
  isJob: string => bool,
}
type world = {...Evidence.world, player: player, partyRoster: unit => option<roster>}
type event = {
  ...ActionTargets.fields,
  target: string,
  id: string,
  time: string,
  effectId: string,
  count: string,
  durationMs: float,
  param1: string,
  x?: Compass.logCoordinate,
  y?: Compass.logCoordinate,
  heading?: float,
  sourceSnapshot: snapshot,
}
type options = {sunrise: string, sunriseUptime: bool, ionCluster: string, witchHunt: string}
type configuration = {options: options}
type context = {state: state, event: event, world: world, context: configuration, nowMs: float}
type captured<'value> = {...context, capture: 'value, query?: PositionQueryFields.outcome}

let evidenceWorld = (world: world) => (world :> Evidence.world)
let personal = ({event, world}: context) => world.player.matches(Some(event.targetId))
let boss = "Wicked Thunder"
