open EncounterDefinition
module Fight = R9sState
type state = Fight.state
type context = Fight.context
module Compass = CompassGeometry

let cardinals = CompassGeometry.cardinals
type coffinLane = Fight.coffinLane
let laneKey = (value: coffinLane) => (value :> string)
let lanes: array<coffinLane> = [OuterWest, InnerWest, InnerEast, OuterEast]
let inner = (lane: coffinLane) => lane == InnerWest || lane == InnerEast

let safeLane = (candidates: array<coffinLane>, direction) => {
  let side = candidates->Array.filter(lane =>
    switch direction {
    | "W" => lane == OuterWest || lane == InnerWest
    | "E" => lane == OuterEast || lane == InnerEast
    | _ => true
    }
  )
  if side->Array.length == 0 {
    "unknown"
  } else if side->Array.every(inner) {
    "inside"
  } else if side->Array.every(lane => !inner(lane)) {
    "outside"
  } else {
    side->Array.find(inner)->Option.mapOr("unknown", laneKey)
  }
}

type guidance = {first: string, second: string, coffin1: string, coffin2: string}
let resolveCoffinLanes = (angle, coffins: array<coffinLane>): option<guidance> => {
  let heading = Compass.modulo(Math.round(2.0 -. angle *. 2.0 /. Math.Constants.pi), 4.0)
  switch (
    Compass.directionAtOption(cardinals, Float.mod(heading +. 2.0, 4.0)),
    Compass.directionAtOption(cardinals, heading),
  ) {
  | (Some(first), Some(second)) =>
    let occupied = lane => coffins->Array.includes(lane)
    Some({
      first,
      second,
      coffin1: safeLane(lanes->Array.filter(lane => !occupied(lane)), first),
      coffin2: safeLane(lanes->Array.filter(occupied), second),
    })
  | _ => None
  }
}

let coffinfiller_suppressMs = ({state}: context) => state.coffins->Array.length == 0 ? 0.0 : 5000.0

let coffinfiller_updateState = ({event, state}: context) => {
  let lane: coffinLane = if event.x < 95.0 {
    OuterWest
  } else if event.x < 100.0 {
    InnerWest
  } else if event.x < 105.0 {
    InnerEast
  } else {
    OuterEast
  }
  {...state, coffins: state.coffins->Array.concat([lane])}
}

type halfMoon = {big: bool, firstRight: bool}
let halfMoons = matchAbility([
  ("B377", {big: false, firstRight: true}),
  ("B379", {big: true, firstRight: true}),
  ("B37B", {big: false, firstRight: false}),
  ("B37D", {big: true, firstRight: false}),
])
let halfMoon_postRun = ({event, state}: context): decision<state> => {
  let {big, firstRight} = halfMoons.require(event.id)
  let next = {...state, coffins: []}
  if state.coffins->Array.length < 2 {
    let alert = if big {
      let values = dict{
        "first": firstRight ? "right" : "left",
        "second": firstRight ? "left" : "right",
      }
      authoredAlert("halfMoonBig", ~options={values: values})
    } else {
      authoredAlert(firstRight ? "global.rightThenLeft" : "global.leftThenRight")
    }
    {state: next, alerts: [alert]}
  } else {
    switch resolveCoffinLanes(event.heading, state.coffins) {
    | None => {diagnostic: InsufficientEvidence}
    | Some({first, second, coffin1, coffin2}) =>
      let values = dict{"first": first, "second": second, "coffin1": coffin1, "coffin2": coffin2}
      {
        state: next,
        alerts: [
          authoredAlert(
            big ? "halfMoonCombinedBig" : "halfMoonCombined",
            ~options={values: values},
          ),
        ],
      }
    }
  }
}

let rules = [
  bindCastExtra({
    id: "coffinfiller",
    eventKind: StartsUsingExtra,
    match: {id: Many(["B368", "B369", "B36A"])},
    suppressMs: Computed(coffinfiller_suppressMs),
    updateState: coffinfiller_updateState,
  }),
  bindCastExtra({
    id: "half-moon",
    eventKind: StartsUsingExtra,
    match: {id: Many(halfMoons.keys)},
    delayMs: Fixed(300.0),
    postRun: halfMoon_postRun,
  }),
]
