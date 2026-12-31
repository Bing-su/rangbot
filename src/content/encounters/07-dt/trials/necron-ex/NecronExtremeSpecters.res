open EncounterDefinition
module Data = NecronExtremeState
module Evidence = PositionEvidence
module Compass = CompassGeometry

type state = Data.state
type source = {sourceId: string}
type observation = {state: state, event: source, world: Evidence.world}

let direction8 = CompassGeometry.direction8

let rows = ["north", "middle", "south"]
let specterCast: castMatch = {abilityId: One("AE3E")}
let center: Compass.point = {x: 100.0, y: 100.0}
let recent: Evidence.options = {maxAgeMs: 30000.0}
let circleOptions: calloutOptions = {severity: Info, durationMs: 6500.0}

let specterPosition = (world, sourceId) =>
  switch Evidence.inspect(world, Some(Id(sourceId)), recent, None) {
  | Evidence.Available({sample}) => Some(sample)
  | Missing(_) => None
  }

let specterRow = y => {
  if y < 99.0 {
    "north"
  } else if y > 101.0 {
    "south"
  } else {
    "middle"
  }
}

let circleAdvice = (state: state, point: Compass.point): decision<state> => {
  let bearing = Compass.bearingRadians(center, point)
  let direction = if Math.abs(point.x -. center.x) < 1.0 {
    "middle"
  } else {
    bearing->Option.mapOr("middle", direction8)
  }
  let hand = state.specterRows->Array.get(0)
  let outer = point.y < 99.0 ? "north" : "south"
  let circleRow = direction == "middle" ? "middle" : outer
  let timing = switch (hand == Some(circleRow), state.circleCasts) {
  | (true, 2) => Some("circleThenDodge")
  | (true, 3) => Some("waitThenCircle")
  | _ => None
  }
  switch (timing, hand) {
  | (Some(key), _) => {
      alerts: [
        authoredAlert(key, ~options={...circleOptions, values: dict{"direction": direction}}),
      ],
    }
  | _ if state.circleCasts <= 6 || state.circleCasts == 8 => {
      alerts: [authoredAlert("circle." ++ direction, ~options=circleOptions)],
    }
  | (_, Some(hand)) if state.specterRows->Array.length <= 2 =>
    let outer = point.y < 100.0 ? "N" : "S"
    let toward = hand == "middle" ? outer : "middle"
    {
      state: {...state, specterRows: []},
      alerts: [
        authoredAlert(
          "circleLean",
          ~options={...circleOptions, values: dict{"direction": direction, "toward": toward}},
        ),
      ],
    }
  | _ => {diagnostic: InsufficientEvidence}
  }
}

// This hit follows two Specter casts and five circles on every route.
let advanceToMacabre = ({state}: Data.context) => {
  ...state,
  specterCasts: max(state.specterCasts, 2),
  circleCasts: max(state.circleCasts, 5),
}

let collectRow = ({state, event, world}: observation): decision<state> =>
  switch specterPosition(world, event.sourceId) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(sample) => {
      state: {...state, specterRows: state.specterRows->Array.concat([specterRow(sample.y)])},
    }
  }

let countSpecter = ({state}: Data.context) => {...state, specterCasts: state.specterCasts + 1}
let firstSpecter = ({state}: Data.context) => state.specterCasts == 1
let announceSafeRow = ({state}: Data.context): decision<state> => {
  let safe = rows->Array.filter(row => !(state.specterRows->Array.includes(row)))
  let next = {...state, specterRows: []}
  switch safe {
  | [row] => {
      state: next,
      alerts: [authoredAlert("specterSpread", ~options={severity: Info, values: dict{"row": row}})],
    }
  | _ => {state: next, diagnostic: InsufficientEvidence}
  }
}

let countCircle = ({state}: observation) => {...state, circleCasts: state.circleCasts + 1}
let announceCircle = ({state, event, world}: observation): decision<state> =>
  switch specterPosition(world, event.sourceId) {
  | Some(sample) => circleAdvice(state, {x: sample.x, y: sample.y})
  | None => {diagnostic: InsufficientEvidence}
  }

let rules = [
  bindExecution({
    id: "mass-macabre-specter-progress",
    eventKind: ActionExecution,
    match: {abilityId: One("AE33"), source: "Necron"},
    updateState: advanceToMacabre,
  }),
  bindTether({
    id: "looming-specter-collect",
    eventKind: Tether,
    match: {id: One("0066")},
    delayMs: Fixed(300.0),
    postRun: collectRow,
  }),
  bindAbility({
    id: "specter-count",
    eventKind: StartsUsing,
    match: specterCast,
    updateState: countSpecter,
  }),
  bindAbility({
    id: "specter-first",
    eventKind: StartsUsing,
    match: specterCast,
    condition: firstSpecter,
    delayMs: Fixed(1000.0),
    postRun: announceSafeRow,
  }),
  bindAbility({
    id: "circle-of-lives",
    eventKind: StartsUsing,
    match: {abilityId: One("AE38")},
    updateState: countCircle,
    delayMs: Fixed(200.0),
    postRun: announceCircle,
  }),
]
