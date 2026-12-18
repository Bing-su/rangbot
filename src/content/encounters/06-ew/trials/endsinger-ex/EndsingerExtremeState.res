module Evidence = PositionEvidence

type corner = NE | SE | SW | NW
type head = {position: CompassGeometry.point, mechanics: array<string>}
type phase = {count: int, endsAt: float}

type state = {
  elenchosCount: int,
  diairesisId: Null.t<string>,
  headPhase: Null.t<phase>,
  heads: dict<head>,
  rewindHeads: dict<head>,
  echoed: array<string>,
}

type context = {state: state}
type cast = {abilityId: string}
type castContext = {state: state, event: cast, nowMs: float}

let boss = "The Endsinger"
let recentPosition: Evidence.options = {maxAgeMs: 1500.0}
let recentHeading: Evidence.options = {...recentPosition, required: "heading"}
let queryTiming: Evidence.timing = {maxAgeMs: 750.0, timeoutMs: 750.0}
let center = 100.0

let initialState = () => {
  elenchosCount: 0,
  diairesisId: Null.null,
  headPhase: Null.null,
  heads: Dict.make(),
  rewindHeads: Dict.make(),
  echoed: [],
}

let quadrant = ({x, y}: CompassGeometry.point): corner => {
  if x < center {
    y < center ? NW : SW
  } else if y < center {
    NE
  } else {
    SE
  }
}

let cornerKey = (value: corner) => (value :> string)
let samplePoint = (value: Evidence.sample) => (value :> CompassGeometry.point)
