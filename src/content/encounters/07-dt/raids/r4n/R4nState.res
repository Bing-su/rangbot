type markPoint = {x: float, y: float, atMs: float}
type cleave = {...PositionEvidence.reference, side: R4nMechanics.side}
external reference: cleave => PositionEvidence.reference = "%identity"

type state = {
  expectedBlasts: int,
  blasts: array<R4nMechanics.direction>,
  sparkCount: int,
  sparkOpeningKnown: bool,
  cleaves: array<cleave>,
  witchFirst: Null.t<markPoint>,
  witchUntilMs: float,
}

let initialState = () => {
  expectedBlasts: 0,
  blasts: [],
  sparkCount: 0,
  sparkOpeningKnown: false,
  cleaves: [],
  witchFirst: Null.null,
  witchUntilMs: 0.0,
}
let boss = "Wicked Thunder"
