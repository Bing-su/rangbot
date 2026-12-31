open EncounterDefinition
module Fight = R6sState
module Compass = CompassGeometry
type state = Fight.state
type context = Fight.context
type placementEvent = {id: string, x: float, y: float, change: string}
type placement = {state: state, event: placementEvent}
type pattern<'value> = {x: float, y: float, value: 'value}

let direction8 = CompassGeometry.direction8
let corners = CompassGeometry.intercardinals

let styles = matchAbility([
  ("93CA", {Fight.red: "marl", blue: "succ", tetherCount: 2}),
  ("9408", {red: "succ", blue: "marl", tetherCount: 2}),
  ("A67D", {red: "marl", blue: "marl", tetherCount: 2}),
  ("A67E", {red: "succ", blue: "succ", tetherCount: 2}),
  ("A67F", {red: "bomb", blue: "succ", tetherCount: 4}),
  ("A680", {red: "wing", blue: "succ", tetherCount: 4}),
  ("A681", {red: "bomb", blue: "marl", tetherCount: 4}),
  ("A682", {red: "wing", blue: "marl", tetherCount: 4}),
])
let opposite = Map.fromArray([("NE", "SW"), ("SE", "NW"), ("SW", "NE"), ("NW", "SE")])
let mirror = Map.fromArray([("NE", "NW"), ("NW", "NE"), ("SE", "SW"), ("SW", "SE")])
let sameSide = Map.fromArray([
  ("N", ["NE", "NW"]),
  ("E", ["NE", "SE"]),
  ("S", ["SE", "SW"]),
  ("W", ["SW", "NW"]),
])
let spam = [
  {x: 100.009, y: 89.999, value: 1},
  {x: 116.001, y: 116.001, value: 2},
  {x: 100.009, y: 100.009, value: 3},
  {x: 110.996, y: 116.001, value: 4},
]
let quicksand = [
  {x: 116.001, y: 83.987, value: "NE"},
  {x: 116.001, y: 116.001, value: "SE"},
  {x: 83.987, y: 116.001, value: "SW"},
  {x: 83.987, y: 83.987, value: "NW"},
]

let cactus = (patterns: array<pattern<'value>>, event: placementEvent) =>
  patterns
  ->Array.find(point =>
    Math.abs(event.x -. point.x) < 0.005 && Math.abs(event.y -. point.y) < 0.005
  )
  ->Option.map(point => point.value)

let isSafeCorner = (corner, actorDir, drawing) =>
  switch drawing {
  | "bomb" => corner != actorDir
  | "wing" => mirror->Map.get(corner) != Some(actorDir)
  | _ =>
    let same =
      sameSide->Map.get(actorDir)->Option.mapOr(false, corners => corners->Array.includes(corner))
    drawing == "marl" ? same : !same
  }

let clearDrawing = ({state, event}: placement) => {
  let id = event.id
  let painting = state.painting->Null.toOption
  let hasTether = painting->Option.mapOr(false, active => active.tethers->Dict.has(id))
  if !Dict.has(state.drawingPlacements, id) && !hasTether {
    state
  } else {
    {
      ...state,
      drawingPlacements: CombatContext.remove(state.drawingPlacements, id),
      painting: state.painting->Null.map(active => {
        ...active,
        tethers: CombatContext.remove(active.tethers, id),
      }),
    }
  }
}
let enemyPlacement = ({event}: placement) => event.id->String.startsWith("4")
let rememberPlacement = ({state, event}: placement) => {
  // Double Style uses the last placement even if the actor moves later.
  let direction =
    Compass.bearingRadians(Fight.center, {x: event.x, y: event.y})
    ->Option.map(direction8)
    ->Null.fromOption
  {...state, drawingPlacements: CombatContext.collect(state.drawingPlacements, event.id, direction)}
}
let lifecycle = ({event}: placement) => event.change == "Add" || event.change == "Remove"

let startStyle = ({state, event}: context) => {
  ...state,
  painting: Null.make({Fight.style: styles.require(event.abilityId), tethers: Dict.make()}),
}
let hasStyle = ({state, event}: context) =>
  state.painting->Null.toOption->Option.isSome && event.sourceId->String.startsWith("4")

let findCorner = (state: state, style: Fight.style, tethers) => {
  let safe =
    tethers
    ->Dict.toArray
    ->Array.reduce(Some(corners), (safe, (actor, tether)) =>
      safe->Option.flatMap(safe =>
        state.drawingPlacements
        ->Dict.get(actor)
        ->Option.flatMap(Null.toOption)
        ->Option.map(
          direction => {
            let drawing = tether == "013F" ? style.red : style.blue
            safe->Array.filter(corner => isSafeCorner(corner, direction, drawing))
          },
        )
      )
    )
  switch safe {
  | Some([dir]) => Some(dir)
  | _ => None
  }
}

let warnStyle = ({state, event}: context): decision<state> =>
  switch state.painting->Null.toOption {
  | None => {}
  | Some({style, tethers}) =>
    let tethers = CombatContext.collect(tethers, event.sourceId, event.id)
    if Dict.size(tethers) < style.tetherCount {
      {state: {...state, painting: Null.make({Fight.style, tethers})}}
    } else {
      let next = {...state, painting: Null.null}
      switch findCorner(state, style, tethers) {
      | Some(dir) =>
        let start = opposite->Map.get(dir)->Option.getOr(dir)
        {
          state: next,
          alerts: [
            authoredAlert("launch", ~options={...info, values: dict{"start": start, "safe": dir}}),
          ],
        }
      | None => {state: next, diagnostic: InsufficientEvidence}
      }
    }
  }

let onSpam = ({event}: placement) => cactus(spam, event)->Option.isSome
let onQuicksand = ({event}: placement) => cactus(quicksand, event)->Option.isSome
let warnSpam = ({event}: placement): decision<state> =>
  switch cactus(spam, event) {
  | Some(2) => {alerts: [authoredAlert("cactus2", ~options=info)]}
  | Some(pattern) => {
      alerts: [
        authoredAlert("cactus", ~options=info)->withValues(
          dict{"pattern": Numeric(Int.toFloat(pattern))},
        ),
      ],
    }
  | None => {}
  }
let warnQuicksand = ({event}: placement): decision<state> =>
  switch cactus(quicksand, event) {
  | Some(dir) => {
      alerts: [authoredAlert("quicksand", ~options={...info, values: dict{"dir": dir}})],
    }
  | None => {}
  }

let rules = [
  observeActor({
    id: "drawing-placement",
    eventKind: ActorSetPos,
    condition: enemyPlacement,
    updateState: rememberPlacement,
  }),
  observeActor({
    id: "drawing-added",
    eventKind: AddedCombatant,
    updateState: clearDrawing,
  }),
  observeActor({id: "drawing-removed", eventKind: RemovedCombatant, updateState: clearDrawing}),
  observeActor({
    id: "drawing-memory-lifecycle",
    eventKind: CombatantMemory,
    condition: lifecycle,
    updateState: clearDrawing,
  }),
  bindAbility({
    id: "double-style",
    eventKind: StartsUsing,
    match: {abilityId: Many(styles.keys), source: Fight.boss},
    updateState: startStyle,
  }),
  bindTether({
    id: "double-style-tethers",
    eventKind: Tether,
    match: {id: Many(["013F", "0140"])},
    condition: hasStyle,
    postRun: warnStyle,
  }),
  bindCastExtra({
    id: "cactus-spam",
    eventKind: StartsUsingExtra,
    match: {id: One("A6A1")},
    condition: onSpam,
    suppressMs: Fixed(9999000.0),
    postRun: warnSpam,
  }),
  bindCastExtra({
    id: "cactus-quicksand",
    eventKind: StartsUsingExtra,
    match: {id: One("9A2C")},
    condition: onQuicksand,
    suppressMs: Fixed(9999000.0),
    postRun: warnQuicksand,
  }),
]
