type spear = {sourceId: string, x: float, y: float, heading: float}
type puddle =
  | N
  | NE
  | SE
  | S
  | SW
  | NW
  | @as("unknown") Unknown
type blessing = | @as("left") Left | @as("right") Right
type aspect = | @as("light") Light | @as("dark") Dark

type state = {
  spears: array<spear>,
  wheelBastionActive: bool,
  penanceActive: bool,
  blessingSafe: Null.t<blessing>,
  seenIntermission: bool,
  earthbound: bool,
  explosionWave: int,
  puddles: array<puddle>,
  aspect: Null.t<aspect>,
  tookTrailTower: bool,
  cometOnYou: bool,
  platform: Null.t<int>,
  platformChangedAtMs: Null.t<float>,
  leyLineActive: bool,
  fireCount: Null.t<int>,
  fireSequenceLength: Null.t<int>,
  fireDirections: array<Null.t<string>>,
}

type context = {state: state}
type personal = {...EncounterDefinition.targetContext, state: state, nowMs: float}
type effect = {targetId: string, effectId: string}
type effectContext = {event: effect, world: EncounterDefinition.targetWorld, state: state}
type cast = {abilityId: string}
type castContext = {event: cast, state: state}

let initialState = () => {
  spears: [],
  wheelBastionActive: false,
  penanceActive: false,
  blessingSafe: Null.null,
  seenIntermission: false,
  earthbound: false,
  explosionWave: 0,
  puddles: [],
  aspect: Null.null,
  tookTrailTower: false,
  cometOnYou: false,
  platform: Null.null,
  platformChangedAtMs: Null.null,
  leyLineActive: false,
  fireCount: Null.null,
  fireSequenceLength: Null.null,
  fireDirections: [],
}

let alexander = "Alexander Resurrected"
let promathia = "Promathia"
let shantotto = "Shantotto the Demon"
let info: EncounterDefinition.calloutOptions = {severity: Info}

let puddleKey = (value: puddle) => (value :> string)
