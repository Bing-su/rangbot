type turret = {side: string, lane: string}
type state = {
  sawDroids: bool,
  turrets: array<turret>,
  blockedCages: array<string>,
  sawCages: bool,
  sawCharge: bool,
}

let initialState = () => {
  sawDroids: false,
  turrets: [],
  blockedCages: [],
  sawCages: false,
  sawCharge: false,
}
