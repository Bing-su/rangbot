type side = | @as("left") LeftSide | @as("right") RightSide
let sideLabel = side =>
  switch side {
  | LeftSide => "left"
  | RightSide => "right"
  }
type pattern = | @as("cross") Cross | @as("diagonal") Diagonal

type state = {
  markerOffset: Null.t<float>,
  cellCount: int,
  exocleaverSeen: bool,
  poly: int,
  polyAction: Null.t<string>,
  tiles: dict<pattern>,
  tileActors: array<PositionEvidence.reference>,
  frontBackTile: Null.t<string>,
  sideTile: Null.t<string>,
  cachexiaSafeSide: Null.t<side>,
  predationSide: Null.t<side>,
  predationDurationMs: Null.t<float>,
  predationCount: int,
  darkSpheres: TargetWindow.t,
}

let source = "Hegemone"
let initialState = () => {
  markerOffset: Null.null,
  cellCount: 0,
  exocleaverSeen: false,
  poly: 0,
  polyAction: Null.null,
  tiles: Dict.make(),
  tileActors: [],
  frontBackTile: Null.null,
  sideTile: Null.null,
  cachexiaSafeSide: Null.null,
  predationSide: Null.null,
  predationDurationMs: Null.null,
  predationCount: 0,
  darkSpheres: TargetWindow.closed,
}
