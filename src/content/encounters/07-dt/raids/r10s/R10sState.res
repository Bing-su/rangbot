type element = | @as("fire") Fire | @as("water") Water
type mechanic = | @as("protean") Protean | @as("stack") Stack | @as("buster") Buster
type phase =
  | @as("one") One
  | @as("snaking") Snaking
  | @as("arenaSplit") ArenaSplit
  | @as("xtremeSnaking") XtremeSnaking

let elementKey = (value: element) => (value :> string)
let mechanicKey = (value: mechanic) => (value :> string)
type snaking = {element: element, mechanic: mechanic}
type dare = Ready | Solo(float) | Double(float) | ClosedUntil(float)
type progress = Unseen | Opening | Tracking(int) | Unknown
type state = {
  phase: phase,
  dare: dare,
  waveDirection: string,
  pendingSnake: Null.t<snaking>,
  progress: progress,
  snakingDebuff: Null.t<element>,
}
let initialState = () => {
  phase: One,
  dare: Ready,
  waveDirection: "unknown",
  pendingSnake: Null.null,
  progress: Unseen,
  snakingDebuff: Null.null,
}

type jobDefinition = {category: option<string>}
type job = {kind: string, definition: option<jobDefinition>}
type player = {matches: string => bool, isRole: string => bool, job: unit => job}
type world = {
  player: player,
  combatStart: unit => option<PositionEvidence.combatStart>,
  actorPosition: ActorPositionEvidence.read,
}
type event = {
  abilityId: string,
  castTimeMs: float,
  targetId: string,
  target: string,
  effectId: string,
  count: string,
  markerId: string,
  flags: string,
  location: string,
  x: float,
  y: float,
}
type context = {event: event, world: world, state: state}

let knownJob = (player: player) => {
  let job = player.job()
  job.kind == "available" && Option.isSome(job.definition)
}
