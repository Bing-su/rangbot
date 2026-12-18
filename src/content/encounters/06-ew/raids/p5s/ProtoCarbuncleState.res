type victim = {id: string, name: string}
type rubyStone = {actor: PositionEvidence.reference, wave: int}

type state = {
  victim: Null.t<victim>,
  rubyOneStones: array<CompassGeometry.point>,
  rubyOneDone: bool,
  cluster: array<rubyStone>,
  clusterAction: Null.t<string>,
  clawHitCount: int,
}

let source = "Proto-Carbuncle"

let initialState = () => {
  victim: Null.null,
  rubyOneStones: [],
  rubyOneDone: false,
  cluster: [],
  clusterAction: Null.null,
  clawHitCount: 0,
}
