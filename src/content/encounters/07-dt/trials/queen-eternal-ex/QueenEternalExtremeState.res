module Evidence = PositionEvidence
type element = | @as("wind") WindElement | @as("earth") EarthElement | @as("ice") IceElement
type phase = | @as("p1") P1 | @as("wind") Wind | @as("earth") Earth | @as("ice") Ice | @as("p2") P2
type side = | @as("left") Left | @as("right") Right
type gravity = | @as("tower") Tower | @as("spread") Spread | @as("cone") Cone
type laser = {actor: Evidence.reference, x: float, y: float}
type link = {sourceId: string, name: string, target: Evidence.reference, offset: int}
type coronation = {links: array<link>, samples: array<laser>, scanning: bool, announced: bool}
type state = {
  phase: phase,
  windKnockback: Null.t<side>,
  gravity: gravity,
  authoritySpread: bool,
  clockwise: Null.t<element>,
  counterclockwise: Null.t<element>,
  coronation: coronation,
}

type context = {state: state}
type cast = {abilityId: string}
type castContext = {state: state, event: cast}
type mapEffect = {location: string, flags: string}
type mapContext = {state: state, event: mapEffect}

let boss = "Queen Eternal"
let emptyCoronation = (scanning): coronation => {links: [], samples: [], scanning, announced: false}
let initialState = () => {
  phase: P1,
  windKnockback: Null.null,
  gravity: Tower,
  authoritySpread: false,
  clockwise: Null.null,
  counterclockwise: Null.null,
  coronation: emptyCoronation(false),
}

let elementKey = (value: element) => (value :> string)
let sideKey = (value: side) => (value :> string)
