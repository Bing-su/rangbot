module Evidence = PositionEvidence

type role = | @as("supports") Supports | @as("dps") Dps
type act =
  | @as("one") OneAct
  | @as("two") TwoAct
  | @as("three") ThreeAct
  | @as("four") FourAct
  | @as("finale") Finale
  | @as("curtain") Curtain
type jump = E | W
type bloodrake = {execution: string, resolved: bool}
type impulse = {action: Null.t<string>, ordinal: int, called: bool}
type state = {
  bloodrakes: int,
  secondBloodrakeEndsAt: Null.t<float>,
  bloodrakeActions: dict<bloodrake>,
  beloneCoilsTwo: bool,
  tetherRole: Null.t<role>,
  debuffRole: Null.t<role>,
  hasRoleCall: bool,
  ignoreChlamys: bool,
  pinaxCount: int,
  wellShiftKnockback: bool,
  act: Null.t<act>,
  markerOffset: Null.t<float>,
  markers: dict<float>,
  hesperosIds: array<string>,
  thornIds: array<string>,
  safeSpotAct: Null.t<act>,
  jumpSide: Null.t<jump>,
  actFourCalled: bool,
  impulse: impulse,
  curtainGroup: int,
  curtainBreaks: int,
}
type player = {matches: string => bool, isRole: string => bool, role: unit => option<string>}
type actor = {...Evidence.actor, role: unit => option<string>}
type world = {
  actor: option<string> => actor,
  actorPosition: ActorPositionEvidence.read,
  combatStart: unit => option<Evidence.combatStart>,
  player: player,
}
type event = {
  ...ActionExecutions.fields,
  id: string,
  source: string,
  targetId: string,
  target: string,
  markerId: string,
  castTimeMs: float,
  durationMs: float,
  effectId: string,
}
type context = {state: state, event: event, world: world, nowMs: float}
type jobContext = {
  world: {
    player: {
      isRole: string => bool,
      hasCapability: string => bool,
      isJob: string => bool,
    },
  },
}

let source = "Hesperos"
let info: EncounterDefinition.calloutOptions = {severity: Info}
let initialState = () => {
  bloodrakes: 0,
  secondBloodrakeEndsAt: Null.null,
  bloodrakeActions: Dict.make(),
  beloneCoilsTwo: false,
  tetherRole: Null.null,
  debuffRole: Null.null,
  hasRoleCall: false,
  ignoreChlamys: false,
  pinaxCount: 0,
  wellShiftKnockback: false,
  act: Null.null,
  markerOffset: Null.null,
  markers: Dict.make(),
  hesperosIds: [],
  thornIds: [],
  safeSpotAct: Null.null,
  jumpSide: Null.null,
  actFourCalled: false,
  impulse: {action: Null.null, ordinal: 0, called: false},
  curtainGroup: 0,
  curtainBreaks: 0,
}

@module("#src/content/CombatContext.res.js")
external shouldWarnForPhysicalTankBuster: jobContext => bool = "shouldWarnForPhysicalTankBuster"

@val @scope("Number") external parseInt: (string, int) => float = "parseInt"
external asEvidence: world => Evidence.world = "%identity"
external executionFields: event => ActionExecutions.fields = "%identity"
external jumpKey: jump => string = "%identity"
external roleKey: role => string = "%identity"
let personal = ({event, world}: context) => world.player.matches(event.targetId)
let name = name => name == "" ? "???" : name
