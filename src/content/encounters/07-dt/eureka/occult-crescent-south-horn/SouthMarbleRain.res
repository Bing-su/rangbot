open EncounterDefinition
open! SouthHornState
module Rules = SouthHornRules
module Pattern = SouthMarblePatterns

let frostCrossNpc = 2014547.0
let frostCrossNpcHex = "1EBD53"
let spawnOverlapMs = 350.0
let puddleDeadlineMs = 500.0
let twisterDelayMs = 5700.0
let twisterEvidenceMs = 750.0

let crossData = (marble: marble, aroundMs) =>
  marble.crossSpawns
  ->Dict.valuesToArray
  ->Array.filter(({atMs}) => atMs >= aroundMs -. spawnOverlapMs)
  ->Array.map(({x, y}): Compass.point => {x, y})

let crossStrategy = (rain, strategy) =>
  switch rain->Null.toOption {
  | Some(1 | 5) => strategy == "cross"
  | Some(2 | 6 | 7) => true
  | _ => false
  }

let expectedCrosses = rain => rain == Some(2) ? 3 : 2
type rainCapture = {rain: Null.t<int>}
let marbleRainCrossQuery_condition = ({state, context}: captured<rainCapture>) =>
  crossStrategy(state.marble.rain, context.options.imitationRainStrategy)
let marbleRainCrossQuery_capture = ({state}: captured<rainCapture>): rainCapture => {
  rain: state.marble.rain,
}
let marbleRainCrossQuery_guard = ({state, capture}: captured<rainCapture>) =>
  state.marble.rain == capture.rain
let marbleRainCrossQuery_request = ({state, nowMs}: captured<rainCapture>) =>
  if (
    crossData(state.marble, nowMs)->Array.length ==
      expectedCrosses(state.marble.rain->Null.toOption)
  ) {
    None
  } else {
    Some(
      PositionQueryFields.npc({
        bnpcId: frostCrossNpc,
        notBeforeMs: ReactionTiming.maximum(0.0, nowMs -. spawnOverlapMs),
        maxAgeMs: puddleDeadlineMs +. spawnOverlapMs,
        timeoutMs: puddleDeadlineMs,
      }),
    )
  }
// Keep the full samples in state as recorded by the position result.
external queriedPoints: array<PositionQueryFields.sample> => array<Compass.point> = "%identity"
let marbleRainCrossQuery_postRun = ({state, query}: captured<rainCapture>): Rules.result =>
  switch PositionQueryFields.positions(query) {
  | Some(samples) =>
    Some({state: {...state, marble: {...state.marble, queriedCrosses: queriedPoints(samples)}}})
  | None => None
  }

type icewindCapture = {rain: Null.t<int>, actor: Null.t<PositionEvidence.reference>}
external bindIcewind: positionRule<
  combatantEvent,
  combatantNameMatch,
  captured<icewindCapture>,
  state,
  decision<state>,
  icewindCapture,
> => trigger = "%identity"

let observedTwister = (event: event, world: Input.world) =>
  ActorPositionEvidence.available(world.actorPosition, event.id, 200.0)
let twisterPosition = (event, world, query) =>
  switch PositionQueryFields.positions(query) {
  | Some(samples) => samples->Array.get(0)->Option.map(sample => (sample.x, sample.heading))
  | None => observedTwister(event, world)->Option.map(sample => (sample.x, sample.heading))
  }
let twisterOrder = (axis, turn) => axis == Pattern.firstTwisterAxis(turn) ? "circles" : "crosses"

let collectTwister = bindIcewind({
  id: "marble-icewind-turn",
  eventKind: AddedCombatant,
  match: {name: "Icewind"},
  condition: ({state}) =>
    switch state.marble.rain->Null.toOption {
    | Some(2 | 6) => true
    | _ => false
    },
  suppressMs: Fixed(1000.0),
  delayMs: Fixed(twisterDelayMs),
  capture: ({event, state, world}) => {
    rain: state.marble.rain,
    actor: world.actor(Some(event.id)).reference,
  },
  guard: ({capture, event, state, world}) =>
    capture.rain == state.marble.rain &&
    capture.actor->Null.toOption->Option.isSome &&
    world.actor(Some(event.id)).matchesReference(capture.actor),
  request: ({event, nowMs, world}) =>
    if observedTwister(event, world)->Option.flatMap(sample => sample.heading)->Option.isSome {
      None
    } else {
      Some(
        PositionQueryFields.actors({
          actorIds: [event.id],
          required: [Heading],
          notBeforeMs: ReactionTiming.maximum(0.0, nowMs -. 200.0),
          maxAgeMs: twisterEvidenceMs,
          timeoutMs: twisterEvidenceMs,
        }),
      )
    },
  postRun: ({event, capture, query, state, world}) =>
    switch (twisterPosition(event, world, query), capture.rain->Null.toOption) {
    | (Some((x, Some(heading))), Some(rain)) =>
      switch Pattern.icewindClock(x, heading, rain) {
      | None => Rules.insufficient
      | Some(turn) =>
        let direct = rain == 2
        let positionAxis = if direct {
          state.marble.side->Null.toOption->Option.map(side => side == W ? NorthSouth : EastWest)
        } else {
          state.marble.crossAxis->Null.toOption
        }
        let order = positionAxis->Option.mapOr("unknown", axis => twisterOrder(axis, turn))
        let key = direct ? "twisterRain2" : "twisterRain6"
        let key = order == "unknown" ? key : key ++ "WithOrder"
        let values = dict{
          "order": order,
          "turn": clockKey(turn),
          "axis": axisKey(Pattern.firstTwisterAxis(turn)),
        }
        {
          state: {...state, marble: {...state.marble, clock: Null.make(turn)}},
          alerts: [authoredAlert(key, ~options={...Rules.info, values})],
        }
      }
    | _ => Rules.insufficient
    },
})

type volleyCapture = {volley: int}
let marbleRainTwoDodge_condition = ({state}: captured<volleyCapture>) =>
  state.marble.rain->Null.toOption == Some(2)
let marbleRainTwoDodge_delayMs = ({event}: captured<volleyCapture>) =>
  ReactionTiming.remaining(event.castTimeMs, 0.0)
let marbleRainTwoDodge_capture = ({state}: captured<volleyCapture>): volleyCapture => {
  volley: state.marble.blizzards,
}
let marbleRainTwoDodge_postRun = ({event, state, capture}: captured<volleyCapture>): Rules.result =>
  switch capture.volley {
  | 1 =>
    let cross = event.abilityId == "7614"
    let location = Input.point(event.x, event.y)->Option.flatMap(Pattern.puddleLocation)
    Pattern.rainTwoFirstDodge(location, cross)->Option.map((direction): decision<state> => {
      alerts: [authoredAlert("global.dir" ++ direction, ~options={severity: cross ? Info : Alert})],
    })
  | 2 if event.abilityId == "7614" =>
    let key = switch state.marble.side->Null.toOption {
    | None => "marbleAxis.eastWest"
    | Some(side) => "marbleSide." ++ sideKey(side)
    }
    Some(Rules.alert(key))
  | 3 => Some(Rules.infoAlert("marbleAvoidTwister"))
  | _ => None
  }

let marbleImitationRainCount_updateState = ({state}: context) => {
  let active = state.marble
  let rain = active.rain->Null.toOption->Option.map(rain => rain + 1)
  {
    ...state,
    marble: {
      ...active,
      rain: rain->Null.fromOption,
      side: Null.null,
      crossAxis: Null.null,
      blizzards: 0,
      queriedCrosses: [],
      clock: rain == Some(5) ? Null.null : active.clock,
    },
  }
}
let isCrossSpawn = event =>
  event.change == "Add" && MemoryFields.memoryNpcId(asMemory(event)) == Some(frostCrossNpcHex)
let marbleRainCrossSpawn_condition = ({event, state}: context) =>
  state.marble.crossSpawns->Dict.has(event.id) || isCrossSpawn(event)
let marbleRainCrossSpawn_postRun = ({event, nowMs, state}: context): Rules.result => {
  let current = state.marble.crossSpawns
  let position = isCrossSpawn(event) ? MemoryFields.memoryPosition(asMemory(event)) : None
  let crosses = switch position {
  | None => Input.remove(current, event.id)
  | Some({x, y}) => Input.collect(current, event.id, {x, y, atMs: nowMs})
  }
  Some({state: {...state, marble: {...state.marble, crossSpawns: crosses}}})
}
let marbleRainCrossPattern_condition = ({state, context}: context) =>
  crossStrategy(state.marble.rain, context.options.imitationRainStrategy)
let marbleRainCrossPattern_postRun = ({state, nowMs}: context): Rules.result =>
  switch state.marble.rain->Null.toOption {
  | None => None
  | Some(rain) =>
    let observed = crossData(state.marble, nowMs -. puddleDeadlineMs)
    let points =
      observed->Array.length == expectedCrosses(Some(rain)) ? observed : state.marble.queriedCrosses
    let {side, crossAxis} = Pattern.crossPattern(points, rain)
    let next = {...state, marble: {...state.marble, side, crossAxis}}
    switch (side->Null.toOption, state.marble.clock->Null.toOption, crossAxis->Null.toOption) {
    | (Some(side), _, _) if rain == 2 =>
      Some({
        state: next,
        alerts: [authoredAlert("marbleSide." ++ sideKey(side), ~options=Rules.info)],
      })
    | (Some(side), _, _) =>
      let key = state.marble.wickedWater ? "marbleRainLaterAndIce" : "marbleRainLater"
      Some({
        state: next,
        alerts: [authoredAlert(key, ~options={...Rules.info, values: dict{"side": sideKey(side)}})],
      })
    | (None, Some(clock), Some(axis)) if rain == 7 =>
      Some({
        state: next,
        alerts: [authoredAlert("twisterOrder." ++ twisterOrder(axis, clock), ~options=Rules.info)],
      })
    | _ => Some({state: next})
    }
  }
let marbleRainWallIcicle_condition = ({context, state}: context) =>
  context.options.imitationRainStrategy == "ice" &&
    switch state.marble.rain->Null.toOption {
    | Some(1 | 5) => true
    | _ => false
    }
let marbleRainWallIcicle_updateState = ({state, event}: context) => {
  let side = Input.point(event.x, event.y)->Option.flatMap(Pattern.wallIcicleSide)->Null.fromOption
  {...state, marble: {...state.marble, side}}
}
let marbleRainBlizzardCount_updateState = ({state}: context) => {
  ...state,
  marble: {...state.marble, blizzards: state.marble.blizzards + 1},
}

let rules = [
  bindAbility({
    id: "marble-imitation-rain-count",
    eventKind: ActionEffect,
    match: {source: marbleDragon, abilityId: One("7687")},
    suppressMs: Fixed(1000.0),
    updateState: marbleImitationRainCount_updateState,
  }),
  bindMemory({
    id: "marble-rain-cross-spawn",
    eventKind: CombatantMemory,
    match: {change: Many(["Add", "Remove"])},
    condition: marbleRainCrossSpawn_condition,
    postRun: marbleRainCrossSpawn_postRun,
  }),
  Rules.castDecision({
    id: "marble-rain-cross-query",
    eventKind: ActionEffect,
    match: {abilityId: One("7797"), source: marbleDragon},
    condition: marbleRainCrossQuery_condition,
    suppressMs: Fixed(1000.0),
    capture: marbleRainCrossQuery_capture,
    guard: marbleRainCrossQuery_guard,
    request: marbleRainCrossQuery_request,
    postRun: marbleRainCrossQuery_postRun,
  }),
  bindAbilityDecision({
    id: "marble-rain-cross-pattern",
    eventKind: ActionEffect,
    match: {abilityId: One("7797"), source: marbleDragon},
    condition: marbleRainCrossPattern_condition,
    delayMs: Fixed(puddleDeadlineMs),
    suppressMs: Fixed(1000.0),
    postRun: marbleRainCrossPattern_postRun,
  }),
  bindCastExtra({
    id: "marble-rain-wall-icicle",
    eventKind: StartsUsingExtra,
    match: {id: One("75E4")},
    condition: marbleRainWallIcicle_condition,
    suppressMs: Fixed(1000.0),
    updateState: marbleRainWallIcicle_updateState,
  }),
  collectTwister,
  bindAbility({
    id: "marble-rain-blizzard-count",
    eventKind: StartsUsing,
    match: {source: marbleDragon, abilityId: Many(["7614", "7602"])},
    suppressMs: Fixed(1000.0),
    updateState: marbleRainBlizzardCount_updateState,
  }),
  Rules.castDecision({
    id: "marble-rain-two-dodge",
    eventKind: StartsUsing,
    match: {source: marbleDragon, abilityId: Many(["7614", "7602"])},
    condition: marbleRainTwoDodge_condition,
    suppressMs: Fixed(1000.0),
    delayMs: Computed(marbleRainTwoDodge_delayMs),
    capture: marbleRainTwoDodge_capture,
    postRun: marbleRainTwoDodge_postRun,
  }),
]
