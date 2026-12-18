module Input = CombatContext
module Compass = CompassGeometry

type element = | @as("fire") Fire | @as("lightning") Lightning
external elementKey: element => string = "%identity"
type partyActor = {id: string, name: Null.t<string>}
type target = {id: string, name: string}
type darklitChain = (partyActor, partyActor)

type crystallizeEffect =
  | @as("red") Red
  | @as("blue") Blue
  | @as("ice") Ice
  | @as("wind") Wind
  | @as("water") Water
  | @as("unholy") Unholy
  | @as("eruption") Eruption
external effectKey: crystallizeEffect => string = "%identity"
type crystallizeAssignment = {name: string, effects: array<crystallizeEffect>}
type crystallize = {
  effects: dict<crystallizeAssignment>,
  hourglasses: dict<string>,
  purple: array<string>,
  startShown: bool,
  tidal: array<string>,
}
type relativityDebuff =
  | @as("shortFire") ShortFire
  | @as("mediumFire") MediumFire
  | @as("longFire") LongFire
  | @as("ice") Ice
external relativityKey: relativityDebuff => string = "%identity"
type waterDuration = | @as("short") Short | @as("medium") Medium | @as("long") Long
external waterKey: waterDuration => string = "%identity"
type eastWest = | @as("east") East | @as("west") West
external sideKey: eastWest => string = "%identity"
type relativityAssignment = {name: string, debuff: relativityDebuff}
type waterAssignment = {name: string, duration: waterDuration}
type relativity = {debuffs: dict<relativityAssignment>, lights: dict<string>, yellow: array<string>}
type apocalypse = {
  debuffs: dict<waterAssignment>,
  firstStackMs: Null.t<float>,
  originalSide: Null.t<eastWest>,
  firstStackSide: Null.t<eastWest>,
  start: Null.t<string>,
  rotation: Null.t<int>,
}
let initialRelativity = (): relativity => {debuffs: dict{}, lights: dict{}, yellow: []}
let initialApocalypse = (): apocalypse => {
  debuffs: dict{},
  firstStackMs: Null.null,
  originalSide: Null.null,
  firstStackSide: Null.null,
  start: Null.null,
  rotation: Null.null,
}
type frostMechanic = | @as("diamond") Diamond | @as("mirror") Mirror | @as("rampant") Rampant
type kick = | @as("getIn") GetIn | @as("getOut") GetOut
external kickKey: kick => string = "%identity"
type frostState = {
  mechanic: Null.t<frostMechanic>,
  firstSlap: Null.t<string>,
  kick: Null.t<kick>,
  icicles: array<string>,
  frigidTargets: array<string>,
  holyDirection: Null.t<string>,
  puddles: array<target>,
  firstHolyLight: bool,
}
let initialFrost = (): frostState => {
  mechanic: Null.null,
  firstSlap: Null.null,
  kick: Null.null,
  icicles: [],
  frigidTargets: [],
  holyDirection: Null.null,
  puddles: [],
  firstHolyLight: false,
}
type oraclePhase =
  | @as("relativity") Relativity
  | @as("apocalypse") Apocalypse
  | @as("darklit") Darklit
  | @as("crystallize") Crystallize
  | @as("done") Done
type utopian = | @as("stacks") Stacks | @as("spread") Spread
external utopianKey: utopian => string = "%identity"
type placement = {facing: string, actor: PositionEvidence.reference}
type faithTether = {id: string, element: element}
type darklit = {chains: array<darklitChain>, stacks: array<string>}
type state = {
  frost: frostState,
  oracle: Null.t<oraclePhase>,
  relativity: relativity,
  apocalypse: apocalypse,
  darklit: darklit,
  crystallize: crystallize,
  utopian: Null.t<utopian>,
  concealSafe: array<string>,
  placements: Null.t<dict<placement>>,
  faithTethers: Null.t<array<faithTether>>,
}

let directions8 = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
let initialState = (): state => {
  frost: initialFrost(),
  oracle: Null.null,
  relativity: initialRelativity(),
  apocalypse: initialApocalypse(),
  darklit: {chains: [], stacks: []},
  crystallize: {effects: dict{}, hourglasses: dict{}, purple: [], tidal: [], startShown: false},
  utopian: Null.null,
  concealSafe: directions8,
  placements: Null.make(dict{}),
  faithTethers: Null.null,
}

let frost = "Usurper of Frost"
let oracle = "Oracle of Darkness"
let center: Compass.point = {x: 100.0, y: 100.0}
type statusKey = {effectId: string, sourceId: string, targetId: string}
type statusEvent = {...statusKey, count: string}
type application = {event: statusEvent}
type effectResult = {kind: string, observation?: application}
external keyOfStatus: statusEvent => statusKey = "%identity"
type world = {
  ...Input.world,
  latestStatusApplication: (string, array<string>) => option<application>,
  statusEffect: statusKey => effectResult,
}
type options = {
  sinboundRotate: string,
  ultimateRel: string,
  apoc: string,
  darklit: string,
  ct: string,
}
type configuration = {options: options}
type context = {
  event: Input.event,
  state: state,
  world: world,
  context: configuration,
  nowMs: float,
  query: option<PositionQueryFields.outcome>,
}
type captured<'capture> = {...context, capture: 'capture}

let isYou = ({event, world}: context) => world.player.matches(event.targetId)
let target = (event: Input.event): target => {id: event.targetId, name: event.target}
external combatWorld: world => Input.world = "%identity"

let rotate8 = CompassGeometry.rotate8
let isCardinal = CompassGeometry.isCardinal
let octant = point => Compass.bearingRadians(center, point)->Option.map(Input.direction8)

let futuresParty = (world: world) => {
  let party =
    world.partyRoster()->Option.mapOr([], roster =>
      roster.event.party->Array.filter(member => member.inParty)
    )
  let ids =
    party->Array.length == 8
      ? party->Array.map(member => member.id)
      : world.partyMembership()->Option.mapOr([], membership => membership.members)
  if ids->Array.length != 8 || !(ids->Array.some(world.player.matches)) {
    None
  } else {
    let members = ids->Array.filterMap(raw => {
      let actor = world.actor(Some(raw))
      actor.id->Option.map(id => {
        let name =
          party
          ->Array.find((member: Input.member) => actor.matches(member.id))
          ->Option.mapOr(Null.null, member => member.name)
        ({id, name}: partyActor)
      })
    })
    let unique = members->Array.map(member => member.id)->Set.fromArray
    unique->Set.size == 8 ? Some(members) : None
  }
}
