type hunt = Idle | Waiting(CompassGeometry.point, float) | CalledUntil(float)
type cleave = {...PositionEvidence.reference, side: R4nMechanics.side}
let reference = (value: cleave) => (value :> PositionEvidence.reference)

type blastPlan = {count: int, durationMs: float}
type spark = Unseen | UnconfirmedFirst | ConfirmedFirst | Later
type state = {
  collecting: Null.t<blastPlan>,
  blasts: array<R4nMechanics.direction>,
  spark: spark,
  cleaves: array<cleave>,
  witch: hunt,
}

let initialState = () => {
  collecting: Null.null,
  blasts: [],
  spark: Unseen,
  cleaves: [],
  witch: Idle,
}
let boss = "Wicked Thunder"
