module Geometry = R12sGeometry
module Compass = CompassGeometry
type inLineOrder = | @as(1) First | @as(2) Second | @as(3) Third | @as(4) Fourth
let orderNumber = (order: inLineOrder) => (order :> int)
type bond = | @as("alpha") Alpha | @as("beta") Beta
let bondKey = (value: bond) => (value :> string)

type fleshState = {
  orders: dict<inLineOrder>,
  bond: Null.t<bond>,
  towers: Geometry.ordered<Geometry.direction>,
  coilStart: Null.t<Geometry.direction>,
  splits: int,
  chainLinks: Geometry.ordered<string>,
}

let orderEffects = EncounterDefinition.matchEffects([
  ("BBC", First),
  ("BBD", Second),
  ("BBE", Third),
  ("D7B", Fourth),
])
let inLineOrder = orderEffects.get

let towerIndex = order => mod(orderNumber(order) + 1, 4)

let personalOrder = (flesh, id) => id->Option.flatMap(id => flesh.orders->Dict.get(id))

type chainDuty = NoCall | Tether(int) | Tower(int)
let betaChain = (state, playerId) => {
  let count = state.chainLinks->Array.length
  if state.bond->Null.toOption != Some(Beta) {
    NoCall
  } else {
    switch personalOrder(state, playerId) {
    | Some(order) if orderNumber(order) == count => NoCall
    | Some(order) if towerIndex(order) + 1 == count => Tower(count)
    | _ => Tether(count)
    }
  }
}

let initialFlesh = () => {
  orders: dict{},
  bond: Null.null,
  towers: [],
  coilStart: Null.null,
  splits: 0,
  chainLinks: [],
}

let towerPatterns: Map.t<Geometry.direction, array<Geometry.direction>> = Map.fromArray([
  ("SE", ["SE", "NW", "SW", "NE"]),
  ("NE", ["NE", "SW", "NW", "SE"]),
  ("NW", ["NW", "SE", "NE", "SW"]),
  ("SW", ["SW", "NE", "SE", "NW"]),
])

// The four quadrant plans belong to Phagocyte Spotlight.
let blobTowerPattern = (point: Compass.point) =>
  Geometry.bearing(point)
  ->Option.flatMap(bearing =>
    Compass.directionAtOption(
      Geometry.intercardinals,
      Math.floor(bearing /. (Math.Constants.pi /. 2.0)),
    )
  )
  ->Option.flatMap(quadrant => towerPatterns->Map.get(quadrant))

let coilExit = (state, opposite) =>
  state.coilStart
  ->Null.toOption
  ->Option.map(start =>
    Geometry.rotate8(
      start,
      Int.toFloat(-2 * state.splits + (opposite->Option.getOr(false) ? 4 : 0)),
    )
  )

let addChainLink = (state, sourceId, targetId) => {
  let identity = sourceId < targetId ? sourceId ++ ":" ++ targetId : targetId ++ ":" ++ sourceId
  state.chainLinks->Array.includes(identity)
    ? state
    : {...state, chainLinks: state.chainLinks->Array.concat([identity])}
}
