open EncounterDefinition
module Fight = P12sState
module Compass = CompassGeometry
type state = Fight.state
type context = Fight.context
type neighbor = {index: int, lean: string}

let pallas = Fight.pallas
let orders = Map.fromArray([
  ("xsct", ["cross", "square", "circle", "triangle"]),
  ("cxts", ["circle", "cross", "triangle", "square"]),
  ("ctsx", ["circle", "triangle", "square", "cross"]),
  ("ctxs", ["circle", "triangle", "cross", "square"]),
  ("tcxs", ["triangle", "circle", "cross", "square"]),
])
let markers = Map.fromArray([
  (0x016f, "circle"),
  (0x0170, "triangle"),
  (0x0171, "square"),
  (0x0172, "cross"),
])
let conceptColors = Map.fromArray([("16183", "red"), ("16184", "blue"), ("16185", "yellow")])
let startingColumns = ["outsideWest", "insideWest", "insideEast", "outsideEast"]
let startingRows = ["northRow", "middleRow", "southRow"]
let inClassical = ({state}: context) =>
  Fight.inPhase(state, "classical1") || Fight.inPhase(state, "classical2")
let personalClassical = context => inClassical(context) && Fight.personal(context)

let neighbors = index => {
  let column = mod(index, 4)
  let row = index / 4
  [
    row > 0 ? Some({index: index - 4, lean: "N"}) : None,
    column < 3 ? Some({index: index + 1, lean: "E"}) : None,
    row < 2 ? Some({index: index + 4, lean: "S"}) : None,
    column > 0 ? Some({index: index - 1, lean: "W"}) : None,
  ]->Array.filterMap(value => value)
}

let findSpot = (classical: Fight.classical, column, debuff): option<Fight.conceptSpot> => {
  let color = index => classical.board->Dict.get(Int.toString(index))
  let blues = [column, column + 4, column + 8]->Array.filter(index => color(index) == Some("blue"))
  switch blues {
  | [blue] =>
    let required = debuff == "alpha" ? "red" : "yellow"
    let adjacent = neighbors(blue)->Array.filter(cell => color(cell.index) == Some(required))
    let spot = (cell: neighbor): Fight.conceptSpot => {column, row: blue / 4, lean: cell.lean}
    switch adjacent {
    | [cell] => Some(spot(cell))
    | _ =>
      let unique =
        adjacent->Array.filter(cell =>
          !(
            neighbors(cell.index)->Array.some(other =>
              other.index != blue && color(other.index) == Some("blue")
            )
          )
        )
      switch unique {
      | [cell] => Some(spot(cell))
      | _ => None
      }
    }
  | _ => None
  }
}

let locationCue = (spot: Fight.conceptSpot, key, durationMs) =>
  switch (startingColumns->Array.get(spot.column), startingRows->Array.get(spot.row)) {
  | (Some(column), Some(row)) => [
      authoredAlert(
        key,
        ~options={
          severity: key == "classicalInitial" ? Info : Alert,
          durationMs,
          values: dict{"column": column, "row": row, "lean": spot.lean},
        },
      ),
    ]
  | _ => []
  }

let invert = (spot: Fight.conceptSpot): Fight.conceptSpot => {
  let lean = switch spot.lean {
  | "N" => "S"
  | "S" => "N"
  | "E" => "W"
  | _ => "E"
  }
  {column: 3 - spot.column, row: 2 - spot.row, lean}
}

let warnSpot = ({state, context}: context): decision<state> => {
  let classical = state.classical
  switch (classical.pair->Null.toOption, classical.debuff->Null.toOption) {
  | (Some(pair), Some(debuff)) if classical.board->Dict.keysToArray->Array.length == 12 =>
    let strategy = context.options.classicalConceptsPairOrder
    let first = classical.round == 1
    let durationMs = first ? 12000.0 : 7000.0
    if strategy == "shapeAndDebuff" {
      {
        alerts: [
          authoredAlert(
            "classicalShape",
            ~options={durationMs, values: dict{"pair": pair, "debuff": debuff}},
          ),
        ],
      }
    } else {
      let column = orders->Map.get(strategy)->Option.mapOr(-1, order => order->Array.indexOf(pair))
      let noFlip = classical.round == 2 && context.options.classicalConcepts2ActualNoFlip
      switch findSpot(classical, noFlip ? 3 - column : column, debuff) {
      | Some(spot) =>
        let next = {...state, classical: {...classical, spot: Null.make(spot)}}
        let alerts = noFlip
          ? locationCue(invert(spot), "classicalFinal", 7000.0)
          : locationCue(spot, first ? "classicalFirst" : "classicalInitial", durationMs)
        {state: next, alerts}
      | None => {diagnostic: InsufficientEvidence}
      }
    }
  | _ => {}
  }
}

let rememberPair = ({state, event}: context) =>
  switch Fight.markerId(state, event.markerId)->Option.flatMap(marker =>
    marker->Float.isFinite ? markers->Map.get(Float.toInt(marker)) : None
  ) {
  | Some(pair) => {...state, classical: {...state.classical, pair: Null.make(pair)}}
  | None => state
  }

let rememberDebuff = ({state, event}: context) => {
  ...state,
  classical: {...state.classical, debuff: Null.make(event.effectId == "DE8" ? "alpha" : "beta")},
}

let rememberBoard = ({state, event}: context) =>
  switch (
    conceptColors->Map.get(event.npcBaseId),
    Compass.measured(event.x),
    Compass.measured(event.y),
  ) {
  | (Some(color), Some(x), Some(y)) =>
    let column = Math.max(0.0, Math.min(3.0, Math.round((x -. 88.0) /. 8.0)))
    let row = Math.max(0.0, Math.min(2.0, Math.round((y -. 84.0) /. 8.0)))
    let index = Float.toInt(row *. 4.0 +. column)
    let board = Dict.copy(state.classical.board)
    board->Dict.set(Int.toString(index), color)
    {...state, classical: {...state.classical, board}}
  | _ => state
  }

let shouldInvert = ({state, context}: context) =>
  Fight.inPhase(state, "classical2") &&
  !context.options.classicalConcepts2ActualNoFlip &&
  context.options.classicalConceptsPairOrder != "shapeAndDebuff"

let warnInversion = ({state}: context): decision<state> =>
  switch state.classical.spot->Null.toOption {
  | Some(spot) => {alerts: locationCue(invert(spot), "classicalFinal", 9700.0)}
  | None => {}
  }

let personalFirst = (context: context) =>
  Fight.inPhase(context.state, "classical1") && Fight.personal(context)
let personalSecond = (context: context) =>
  Fight.inPhase(context.state, "classical2") && Fight.personal(context)
let debuffValue = (state: state) =>
  dict{"debuff": state.classical.debuff->Null.toOption->Option.getOr("unknown")}
let warnBaitFirst = ({state}: context): decision<state> => {
  alerts: [
    authoredAlert("classicalBaitFirst", ~options={durationMs: 8000.0, values: debuffValue(state)}),
  ],
}
let warnBaitSecond = ({state}: context): decision<state> => {
  alerts: [authoredAlert("classicalBaitSecond", ~options={values: debuffValue(state)})],
}
let warnFollowup = ({state}: context): decision<state> => {
  alerts: [authoredAlert(Fight.inPhase(state, "classical2") ? "moveAvoidShapes" : "moveAway")],
}

let rules = [
  bindMarkerObserver({
    id: "classical-marker",
    eventKind: HeadMarker,
    condition: personalClassical,
    updateState: rememberPair,
  }),
  bindEffect({
    id: "classical-debuff",
    eventKind: GainsEffect,
    match: {effectId: Many(["DE8", "DE9"])},
    condition: personalClassical,
    updateState: rememberDebuff,
  }),
  bindCombatant({
    id: "classical-board",
    eventKind: AddedCombatant,
    match: {npcBaseId: Many(conceptColors->Map.keys->Array.fromIterator)},
    condition: inClassical,
    updateState: rememberBoard,
  }),
  bindAbility({
    id: "classical-location",
    eventKind: StartsUsing,
    match: {abilityId: One(P12sCommon.classicalId), source: pallas},
    delayMs: Fixed(8500.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("pallas-phase")}},
    postRun: warnSpot,
  }),
  bindAbility({
    id: "classical-inversion",
    eventKind: StartsUsing,
    match: {abilityId: One("8336"), source: pallas},
    condition: shouldInvert,
    postRun: warnInversion,
  }),
  bindEffect({
    id: "palladian-ray-first",
    eventKind: LosesEffect,
    match: {effectId: One("E04")},
    condition: personalFirst,
    postRun: warnBaitFirst,
  }),
  bindTetherSources({
    id: "palladian-ray-second",
    eventKind: Tether,
    match: {id: One("0001"), sources: Many(["Concept of Fire", "Concept of Earth"])},
    condition: personalSecond,
    postRun: warnBaitSecond,
  }),
  bindExecution({
    id: "palladian-ray-follow-up",
    eventKind: ActionExecution,
    match: {abilityId: One("8323"), source: pallas},
    delayMs: Fixed(2500.0),
    suppressMs: Fixed(1000.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("pallas-phase")}},
    postRun: warnFollowup,
  }),
]
