open EncounterDefinition
module Compass = CompassGeometry
type state = WorqorState.state

type evidence = {
  sourceId: string,
  x: option<Compass.logCoordinate>,
  y: option<Compass.logCoordinate>,
  heading: option<Compass.logCoordinate>,
}
type captureContext = {state: state, event: evidence}
type tether = {sourceId: string}
type tetherContext = {state: state, event: tether}
type stateContext = {state: state}
type route = {first: array<string>, second: array<string>}
type stage = Start | Move

let boss = "Ryoqor Terteh"
let cast = castFrom(boss)
let center: Compass.point = {x: -108.0, y: 119.0}
let unknown = {first: [], second: []}

let iceScream = (x, y, heading) =>
  Compass.bearingRadians(center, {x, y})->Option.flatMap(position => {
    let quarterTurn = Math.Constants.pi /. 2.0
    let origin = Float.mod(Math.round(position /. quarterTurn), 4.0)
    let facing = Float.mod(Math.round(Compass.headingBearingRadians(heading) /. quarterTurn), 4.0)
    switch origin +. facing {
    | 1.0 => Some("NE")
    | 5.0 => Some("SW")
    | 3.0 => Some(origin == 1.0 || origin == 2.0 ? "SE" : "NW")
    | _ => None
    }
  })

let frozenSwirl = (x, y) =>
  if x == center.x || y == center.y {
    None
  } else {
    Some((y < center.y ? "N" : "S") ++ (x < center.x ? "W" : "E"))
  }

let openingRoute = (round, tethered): route =>
  if tethered->Array.length != 2 {
    unknown
  } else if round == 1 {
    {
      first: tethered,
      second: Compass.intercardinals->Array.filter(direction =>
        !Array.includes(tethered, direction)
      ),
    }
  } else if tethered->Array.every(direction => direction->String.startsWith("N")) {
    {first: ["N"], second: ["S"]}
  } else if tethered->Array.every(direction => direction->String.startsWith("S")) {
    {first: ["S"], second: ["N"]}
  } else {
    unknown
  }

let safeDirections = (state: state) => {
  let {cleaves, tethers} = state.coldFeat
  let delayed =
    tethers->Array.filterMap(actor => cleaves->Dict.get(actor)->Option.flatMap(Null.toOption))
  switch state.fluffleCount->Null.toOption {
  | Some(round)
    if round != 0 && tethers->Array.length >= 2 && delayed->Array.length == tethers->Array.length =>
    if round < 3 {
      openingRoute(
        round,
        Compass.intercardinals->Array.filter(direction => delayed->Array.includes(direction)),
      )
    } else {
      let tethered = Set.fromArray(tethers)
      let immediate =
        cleaves
        ->Dict.toArray
        ->Array.filterMap(((actor, direction)) => tethered->Set.has(actor) ? None : Some(direction))
        ->Set.fromArray
      let first =
        Compass.intercardinals->Array.filter(direction =>
          !(immediate->Set.has(Null.make(direction)))
        )
      if immediate->Set.has(Null.null) || first->Array.length != 1 {
        unknown
      } else {
        let second =
          Compass.intercardinals->Array.filter(direction => !Array.includes(delayed, direction))
        {first, second: second->Array.length == 1 ? second : []}
      }
    }
  | _ => unknown
  }
}

let advice = (stage, directions) => {
  let start = stage == Start
  let timing: calloutOptions = {
    severity: start ? Alert : Info,
    durationMs: start ? 9500.0 : 3000.0,
  }
  switch (directions->Array.get(0), directions->Array.get(1)) {
  | (None, _) => authoredAlert(start ? "avoidUntethered" : "avoidRemaining", ~options=timing)
  | (Some(first), None) =>
    authoredAlert(
      start ? "startDirection" : "moveDirection",
      ~options={...timing, values: dict{"first": first}},
    )
  | (Some(first), Some(second)) =>
    authoredAlert(
      start ? "startEither" : "moveEither",
      ~options={...timing, values: dict{"first": first, "second": second}},
    )
  }
}

let recordCleave = (state: state, sourceId, direction) => {
  let cleaves = Dict.copy(state.coldFeat.cleaves)
  cleaves->Dict.set(sourceId, Null.fromOption(direction))
  {...state, coldFeat: {...state.coldFeat, cleaves}}
}

let coldFeatCast: castMatch = {abilityId: One("8DAA"), source: boss}
let rules = [
  cast("frosting-fracas", One("8DB8"), aoe()),
  bindAbility({
    id: "fluffle-up",
    eventKind: StartsUsing,
    match: {abilityId: One("8DA9"), source: boss},
    updateState: ({state}: stateContext) => {
      ...state,
      fluffleCount: state.fluffleCount->Null.map(count => count + 1),
      coldFeat: WorqorState.emptyColdFeat(),
    },
  }),
  bindAbility({
    id: "ice-scream",
    eventKind: StartsUsing,
    match: {abilityId: One("8DAE"), source: "Rorrloh Teh"},
    updateState: ({event, state}: captureContext) => {
      let direction = switch (
        event.x->Compass.measured,
        event.y->Compass.measured,
        event.heading->Compass.measured,
      ) {
      | (Some(x), Some(y), Some(heading)) => iceScream(x, y, heading)
      | _ => None
      }
      recordCleave(state, event.sourceId, direction)
    },
  }),
  bindAbility({
    id: "frozen-swirl",
    eventKind: StartsUsing,
    match: {abilityId: One("8DAF"), source: "Qorrloh Teh"},
    updateState: ({event, state}: captureContext) => {
      let direction = switch (event.x->Compass.measured, event.y->Compass.measured) {
      | (Some(x), Some(y)) => frozenSwirl(x, y)
      | _ => None
      }
      recordCleave(state, event.sourceId, direction)
    },
  }),
  bindTether({
    id: "cold-feat-tether",
    eventKind: Tether,
    match: {id: One("0110"), target: boss},
    condition: ({event, state}: tetherContext) =>
      !Array.includes(state.coldFeat.tethers, event.sourceId),
    updateState: ({event, state}: tetherContext) => {
      ...state,
      coldFeat: {
        ...state.coldFeat,
        tethers: state.coldFeat.tethers->Array.concat([event.sourceId]),
      },
    },
  }),
  bindAbility({
    id: "cold-feat",
    eventKind: StartsUsing,
    match: coldFeatCast,
    postRun: ({state}: stateContext) => {
      let {first, second} = safeDirections(state)
      {
        state: {...state, coldFeat: {...state.coldFeat, followup: second}},
        alerts: [advice(Start, first)],
      }
    },
  }),
  bindAbility({
    id: "cold-feat-followup",
    eventKind: StartsUsing,
    match: coldFeatCast,
    delayMs: Fixed(9500.0),
    task: {cancelOn: {triggerId: Many(["fluffle-up", "arena-opening"])}},
    postRun: ({state}: stateContext) => {
      state: {...state, coldFeat: WorqorState.emptyColdFeat()},
      alerts: [advice(Move, state.coldFeat.followup)],
    },
  }),
  cast(
    "sparkling-sprinkling",
    One("8F69"),
    callout("avoidLinesThenSpread", ~options={severity: Info, durationMs: 8000.0}),
  ),
]
