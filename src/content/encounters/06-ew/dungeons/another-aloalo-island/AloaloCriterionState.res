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
type ketuduke = {
  crystalRound: int,
  crystals: array<crystal>,
  net: array<status>,
  buff: Null.t<buff>,
  buffPartner: Null.t<status>,
  hydroRound: int,
  hydroCast: Null.t<hydroCast>,
  hydroEffect: Null.t<string>,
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
type statice = {
  bullets: Null.t<array<bullet>>,
  trapshooting: array<grouping>,
  chamber: Null.t<int>,
  popChamber: Null.t<int>,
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
    buff: Null.null,
    buffPartner: Null.null,
    hydroRound: 0,
    hydroCast: Null.null,
    hydroEffect: Null.null,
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
    chamber: Null.null,
    popChamber: Null.null,
    darts: [],
    missiles: [],
    claws: [],
    pinwheeling: false,
    tethers: [],
  },
}
