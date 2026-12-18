type flickering = {east: array<string>, west: array<string>}
type state = {
  sweeps: array<string>,
  sawDroids: bool,
  turretSide: Null.t<string>,
  flickering: flickering,
  blockedCages: array<string>,
  sawCages: bool,
  sawCharge: bool,
}

let emptyTurrets = (): flickering => {east: [], west: []}
let initialState = () => {
  sweeps: [],
  sawDroids: false,
  turretSide: Null.null,
  flickering: emptyTurrets(),
  blockedCages: [],
  sawCages: false,
  sawCharge: false,
}
