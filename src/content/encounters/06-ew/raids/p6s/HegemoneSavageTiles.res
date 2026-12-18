open EncounterDefinition
open HegemoneSavageState
module Evidence = PositionEvidence
module Position = PositionQueryFields

type tile = {location: string, label: string, x: int, y: int}
type event = {...ActionExecutions.fields, targetId: string, location: string, flags: string}
type observation = {state: state, event: event, world: Evidence.world, nowMs: float}
type snapshot = {key: string}
type planning = {...observation, capture: snapshot, query?: Position.outcome}

external executionFields: event => ActionExecutions.fields = "%identity"
let executionKey = (event: event) => ActionExecutions.actionExecutionKey(executionFields(event))
let crossFlag = "00020001"
let diagonalFlag = "00400020"
let evidence: Evidence.options = {maxAgeMs: 500.0}
let info = {severity: Info, durationMs: 10000.0}

let rows = [
  [("01", "cornerNW"), ("02", "outsideNNW"), ("03", "outsideNNE"), ("04", "cornerNE")],
  [("0F", "outsideWNW"), ("05", "insideNW"), ("06", "insideNE"), ("10", "outsideENE")],
  [("0D", "outsideWSW"), ("07", "insideSW"), ("08", "insideSE"), ("0E", "outsideESE")],
  [("09", "cornerSW"), ("0A", "outsideSSW"), ("0B", "outsideSSE"), ("0C", "cornerSE")],
]
let tiles =
  rows
  ->Array.mapWithIndex((row, y) =>
    row->Array.mapWithIndex(((location, label), x) => {location, label, x, y})
  )
  ->Array.flat
let order = [
  "insideNW",
  "insideNE",
  "insideSW",
  "insideSE",
  "cornerNW",
  "cornerNE",
  "cornerSW",
  "cornerSE",
  "outsideNNW",
  "outsideNNE",
  "outsideSSW",
  "outsideSSE",
  "outsideWNW",
  "outsideENE",
  "outsideWSW",
  "outsideESE",
]
let pairedTile = Map.fromArray([
  ("insideNW", "outsideSSW"),
  ("insideNE", "outsideSSE"),
  ("insideSW", "outsideNNW"),
  ("insideSE", "outsideNNE"),
  ("cornerNW", "outsideWSW"),
  ("cornerNE", "outsideESE"),
  ("cornerSE", "outsideENE"),
  ("cornerSW", "outsideWNW"),
])
let frontBackTiles = ["outsideNNW", "outsideNNE", "outsideSSW", "outsideSSE"]
let sideTiles = ["outsideWNW", "outsideENE", "outsideWSW", "outsideESE"]
let westTiles = ["insideNW", "insideSW", "cornerNW", "cornerSW"]
let eastTiles = ["insideNE", "insideSE", "cornerNE", "cornerSE"]
let safeCounts = Map.fromArray([(1, 4), (2, 1), (3, 2), (5, 2), (6, 4), (7, 1), (8, 4)])

let positionLocation = (sample: Evidence.sample) => {
  let x = Math.floor((sample.x -. 83.0) /. 10.0)
  let y = Math.floor((sample.y -. 83.0) /. 10.0)
  tiles
  ->Array.find(tile => Int.toFloat(tile.x) == x && Int.toFloat(tile.y) == y)
  ->Option.map(tile => tile.location)
}

let safeTiles = (state: state, tethered) => {
  let blocked = Set.make()
  let measured =
    state.tiles
    ->Dict.toArray
    ->Array.every(((location, pattern)) =>
      switch tiles->Array.find(tile => tile.location == location) {
      | None => false
      | Some(anchor) =>
        let isCross = (pattern == Cross) != tethered->Set.has(location)
        tiles->Array.forEach(tile => {
          let dx = Math.Int.abs(anchor.x - tile.x)
          let dy = Math.Int.abs(anchor.y - tile.y)
          let hit = isCross ? dx == 0 || dy == 0 : dx == dy
          if hit {
            blocked->Set.add(tile.label)
          }
        })
        true
      }
    )
  measured ? order->Array.filter(tile => !(blocked->Set.has(tile))) : []
}

let resolveCachexia = (state: state, front): decision<state> =>
  switch state.predationSide->Null.toOption {
  | None => {state: state}
  | Some(side) =>
    let allowed = side == LeftSide ? westTiles : eastTiles
    let next = {...state, cachexiaSafeSide: Null.make(side)}
    switch front->Array.find(tile => allowed->Array.includes(tile)) {
    | Some(anchor) =>
      switch pairedTile->Map.get(anchor) {
      | Some(pair) =>
        let alert = authoredAlert(
          "polySix",
          ~options={
            ...info,
            values: dict{"side": sideLabel(side), "dir1": anchor, "dir2": pair},
          },
        )
        {state: next, alerts: [alert]}
      | None => {state: next}
      }
    | None => {state: next}
    }
  }

let guidePair = (state: state, first, second): decision<state> => {
  state,
  alerts: [
    authoredAlert("polyPair", ~options={...info, values: dict{"dir1": first, "dir2": second}}),
  ],
}

let resolvePoly = (state: state, safe): decision<state> =>
  if safeCounts->Map.get(state.poly) != Some(safe->Array.length) {
    {state: state}
  } else {
    switch (state.poly, safe->Array.get(0), safe->Array.get(1)) {
    | (1 | 8, Some("insideNW"), _) => guidePair(state, "insideWest", "outsideEast")
    | (1 | 8, Some("insideNE"), _) => guidePair(state, "insideEast", "outsideWest")
    | (2 | 7, Some(first), _) => {
        state,
        alerts: [authoredAlert("polySingle", ~options={...info, values: dict{"dir1": first}})],
      }
    | (3, Some(first), Some(second)) => guidePair(state, first, second)
    | (5, Some(first), Some(second))
      if frontBackTiles->Array.includes(first) && sideTiles->Array.includes(second) => {
        state: {...state, frontBackTile: Null.make(first), sideTile: Null.make(second)},
      }
    | (6, Some(first), Some(second)) => resolveCachexia(state, [first, second])
    | _ => {state: state}
    }
  }

let collectTethers = ({state, event, world}: observation) => {
  let refs = Map.fromArray(
    state.tileActors->Array.map((actor: Evidence.reference) => (actor.id, actor)),
  )
  [event.sourceId, event.targetId]->Array.forEach(id =>
    switch world.actor(Some(id)).reference->Null.toOption {
    | Some(actor) => refs->Map.set(actor.id, actor)
    | None => ()
    }
  )
  {...state, tileActors: refs->Map.values->Array.fromIterator}
}

let knownLocation = ({event}: observation) => event.location != "00"

let collectTile = ({state, event}: observation) => {
  let tiles = Dict.copy(state.tiles)
  let pattern = event.flags == crossFlag ? Cross : Diagonal
  tiles->Dict.set(event.location, pattern)
  {...state, tiles}
}

let rememberPoly = ({state, event}: planning) => {
  ...state,
  polyAction: Null.make(executionKey(event)),
}

let capturePoly = ({event}: planning): snapshot => {key: executionKey(event)}
let currentPoly = ({capture, state}: planning) =>
  state.polyAction->Null.toOption == Some(capture.key)

let requestTiles = ({state, nowMs}: planning) =>
  if state.tileActors->Array.length == 0 {
    None
  } else {
    Some(
      Position.actors({
        actorIds: state.tileActors->Array.map((actor: Evidence.reference) => actor.id),
        notBeforeMs: nowMs,
        maxAgeMs: 500.0,
        timeoutMs: 500.0,
      }),
    )
  }

let warnPoly = (context: planning): decision<state> => {
  let {state, world} = context
  let next = {
    ...state,
    poly: state.poly + 1,
    tiles: Dict.make(),
    tileActors: [],
    frontBackTile: Null.null,
    sideTile: Null.null,
    cachexiaSafeSide: Null.null,
  }
  if next.poly == 4 {
    {state: next}
  } else if state.tiles->Dict.keysToArray->Array.length < 2 {
    {state: next, diagnostic: InsufficientEvidence}
  } else {
    let tethered = Set.make()
    let located = state.tileActors->Array.every(actor =>
      switch Evidence.sample(world, Null.make(actor), evidence, context.query)->Option.flatMap(
        positionLocation,
      ) {
      | Some(location) =>
        tethered->Set.add(location)
        true
      | None => false
      }
    )
    located
      ? resolvePoly(next, safeTiles(state, tethered))
      : {state: next, diagnostic: InsufficientEvidence}
  }
}

let polyominoid = bindPositionExecution({
  id: "polyominoid",
  eventKind: ActionExecution,
  match: {abilityId: Many(["7866", "7868"]), source},
  updateState: rememberPoly,
  capture: capturePoly,
  guard: currentPoly,
  delayMs: Fixed(2000.0),
  request: requestTiles,
  postRun: warnPoly,
})

let rules = [
  bindTether({
    id: "polyominoid-tethers",
    eventKind: Tether,
    match: {id: One("00CF")},
    updateState: collectTethers,
  }),
  bindMapEffect({
    id: "polyominoid-map",
    eventKind: MapEffect,
    match: {flags: Many([crossFlag, diagonalFlag])},
    condition: knownLocation,
    updateState: collectTile,
  }),
  polyominoid,
]
