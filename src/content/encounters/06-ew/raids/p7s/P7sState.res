type harvest = | @as("famine") Famine | @as("death") Death | @as("war") War
type purgation = | @as("stack") Stack | @as("spread") Spread
let purgationLabel = effect =>
  switch effect {
  | Stack => "stack"
  | Spread => "spread"
  }

type state = {
  fruit: int,
  eggs: array<PositionEvidence.reference>,
  markerOffset: Null.t<float>,
  roots: int,
  bonds: Null.t<purgation>,
  harvest: Null.t<harvest>,
  purgation: array<Null.t<purgation>>,
  inPurgation: bool,
  purgationIndex: int,
  purgationResolved: int,
  purgationResolvedAtMs: Null.t<float>,
}

let source = "Agdistis"

let initialState = () => {
  fruit: 0,
  eggs: [],
  markerOffset: Null.null,
  roots: 0,
  bonds: Null.null,
  harvest: Null.null,
  purgation: [Null.null, Null.null, Null.null, Null.null],
  inPurgation: false,
  purgationIndex: 0,
  purgationResolved: 0,
  purgationResolvedAtMs: Null.null,
}
