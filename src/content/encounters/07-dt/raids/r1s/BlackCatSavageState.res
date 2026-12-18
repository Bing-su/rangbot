type side = | @as("east") East | @as("west") West
type half = | @as("north") North | @as("south") South
type paw = {side: side, half: Null.t<half>, resolved: bool, outsideFirst: bool}
type leap = {side: side, half: Null.t<half>, resolved: bool}
type target = {id: string, name: string}
type state = {
  placements: dict<CompassGeometry.point>,
  pawprint: Null.t<target>,
  paw: Null.t<paw>,
  crossing: Null.t<leap>,
}

let initialState = () => {
  placements: Dict.make(),
  pawprint: Null.null,
  paw: Null.null,
  crossing: Null.null,
}
