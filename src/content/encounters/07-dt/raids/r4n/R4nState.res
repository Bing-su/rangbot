type hunt = Idle | Waiting(CompassGeometry.point, float) | CalledUntil(float)
type cleave = {...PositionEvidence.reference, side: R4nMechanics.side}
let reference = (value: cleave) => (value :> PositionEvidence.reference)

type spark = Unseen | UnconfirmedFirst | ConfirmedFirst | Later
type state = {
  spark: spark,
  cleaves: array<cleave>,
  witch: hunt,
}

let initialState = () => {
  spark: Unseen,
  cleaves: [],
  witch: Idle,
}
let boss = "Wicked Thunder"
