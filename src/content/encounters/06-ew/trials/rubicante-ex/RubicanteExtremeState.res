type mark = {name: string, onYou: bool}
type assignment = | @as("stack") Stack | @as("flare") Flare
type brand = {effect: assignment, role: Null.t<string>}
type safe = | @as("cardinal") Cardinal | @as("intercardinal") Intercardinal

type state = {
  markerOffset: Null.t<float>,
  ordeal: int,
  ordealImpactDeadlineMs: Null.t<float>,
  innerRing: Null.t<string>,
  middleRing: Null.t<string>,
  rotations: dict<string>,
  stackTarget: Null.t<mark>,
  hasFlare: bool,
  brandMarks: dict<brand>,
  firstSafe: Null.t<safe>,
  dualfireOnYou: bool,
  clawNumber: Null.t<float>,
  clawCount: int,
}
type context = {state: state}
type mapEvent = {location: string, flags: string}
type mapContext = {state: state, event: mapEvent}

let boss = "Rubicante"
let initialState = () => {
  markerOffset: Null.null,
  ordeal: 0,
  ordealImpactDeadlineMs: Null.null,
  innerRing: Null.null,
  middleRing: Null.null,
  rotations: Dict.make(),
  stackTarget: Null.null,
  hasFlare: false,
  brandMarks: Dict.make(),
  firstSafe: Null.null,
  dualfireOnYou: false,
  clawNumber: Null.null,
  clawCount: 0,
}

let safeKey = (value: safe) => (value :> string)
