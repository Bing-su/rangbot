type turret = {side: string, lane: string}
type state = {
  sweeps: OrigenicsSweeps.t,
  sawDroids: bool,
  turrets: array<turret>,
  blockedCages: array<string>,
  sawCages: bool,
  sawCharge: bool,
}

let initialState = () => {
  sweeps: OrigenicsSweeps.empty(),
  sawDroids: false,
  turrets: [],
  blockedCages: [],
  sawCages: false,
  sawCharge: false,
}
