type state = {
  addTrainId: Null.t<string>,
  hailCar: Null.t<int>,
  hailLandingSide: DoomtrainGeometry.cardinal,
  hailMoveCount: DoomtrainGeometry.hailMoves,
  hailActorId: Null.t<string>,
  findingHailActor: bool,
  hailArmed: bool,
}

let initialState = () => {
  addTrainId: Null.null,
  hailCar: Null.null,
  hailLandingSide: DoomtrainGeometry.N,
  hailMoveCount: DoomtrainGeometry.Four,
  hailActorId: Null.null,
  findingHailActor: false,
  hailArmed: true,
}
