module Input = CombatContext
type member = {id: string, name: string}
type status = {...member, effectId: string, count: string}
type crystal = {id: string, x: float, y: float, horizontal: bool}
type direction = | @as("cw") Cw | @as("ccw") Ccw
type turns = {direction: Null.t<direction>, count: Null.t<int>}
type grouping = | @as("spread") Spread | @as("stack") Stack
let groupingKey = (value: grouping) => (value :> string)
type range = | @as("in") In | @as("out") Out
let rangeKey = (value: range) => (value :> string)
type buff = | @as("fetters") Fetters | @as("bubble") Bubble
let buffKey = (value: buff) => (value :> string)
type hydroCast = {abilityId: string, expiresAtMs: float}
type bubbleAssignment = {buff: buff, partner: Null.t<status>}
type ketuduke = {
  crystalRound: int,
  crystals: array<crystal>,
  net: array<status>,
  assignment: Null.t<bubbleAssignment>,
  hydroRound: int,
  hydroCast: Null.t<hydroCast>,
  first: Null.t<grouping>,
  roleStacks: bool,
  stackTargets: array<member>,
  twintide: Null.t<range>,
}
type lala = {
  boss: turns,
  player: turns,
  unseen: Null.t<string>,
  planar: array<status>,
  planarResolved: bool,
  spatialResolved: bool,
}
type bullet = {action: string, dud: bool}
type chamber = Unassigned | Available(int) | ReservedForPop(int)
type statice = {
  bullets: Null.t<array<bullet>>,
  trapshooting: array<grouping>,
  chamber: chamber,
  darts: array<member>,
  missiles: array<member>,
  claws: array<member>,
  pinwheeling: bool,
  tethers: array<member>,
}
type state = {ketuduke: ketuduke, lala: lala, statice: statice}
type context = Input.input<state>

let emptyTurns: turns = {direction: Null.null, count: Null.null}
let initialState = (): state => {
  ketuduke: {
    crystalRound: 0,
    crystals: [],
    net: [],
    assignment: Null.null,
    hydroRound: 0,
    hydroCast: Null.null,
    first: Null.null,
    roleStacks: false,
    stackTargets: [],
    twintide: Null.null,
  },
  lala: {
    boss: emptyTurns,
    player: emptyTurns,
    unseen: Null.null,
    planar: [],
    planarResolved: false,
    spatialResolved: false,
  },
  statice: {
    bullets: Null.make([]),
    trapshooting: [],
    chamber: Unassigned,
    darts: [],
    missiles: [],
    claws: [],
    pinwheeling: false,
    tethers: [],
  },
}
