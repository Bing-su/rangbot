open EncounterDefinition
module Fight = TyrantSavageState
type state = Fight.state
type context = Fight.context
type guidedContext = Fight.guidedContext
type guidance = Fight.guidance

let center = 100.0
let tethers: tetherMatch = {id: Many(["0039", "00F9"])}
let arenaTask = {cancelOn: {triggerId: One("arena-tethers-reset")}}
let puddleDurationMs = 6000.0
let towerDurationMs = castTimeMs => Math.max(1.0, castTimeMs -. 4000.0)

let requestPlayer = (world: Fight.world) =>
  world.player.id->Option.map(id =>
    PositionQueryFields.actors({actorIds: [id], maxAgeMs: 1000.0, timeoutMs: 1000.0})
  )

let queriedPlayer = (world: Fight.world, query) =>
  query
  ->PositionQueryFields.positions
  ->Option.flatMap(positions =>
    positions->Array.find(sample => world.player.matches(sample.actorId))
  )

let frontOfMeteorLines = (x, pattern: Fight.meteorain) => x < center == (pattern == WestIn)

let stretchDirection = (x, y) => {
  if x == center || y == center {
    None
  } else if x > center {
    Some(y < center ? "SW" : "NW")
  } else {
    Some(y < center ? "SE" : "NE")
  }
}

let arenaSplit = ({state}: context) => state.phase == ArenaSplit
let personalTether = ({event, world}: context) => world.player.matches(event.targetId)
let meteorainMap_condition = arenaSplit
let meteorainMap_updateState = ({event, state}: context) => {
  ...state,
  meteorain: Null.make(event.location == "16" ? Fight.WestIn : Fight.WestOut),
}
let meteorTethersCollect_condition = ({state}: context) =>
  (state.phase == ArenaSplit && state.tethers->Array.length < 4) || state.phase == Ecliptic

let meteorTethersCollect_updateState = ({event, state, world}: context) =>
  switch world.actor(Some(event.targetId)).id {
  | Some(id) if !(state.tethers->Array.includes(id)) => {
      ...state,
      tethers: state.tethers->Array.concat([id]),
    }
  | _ => state
  }

let arenaTetherStretchLater = bindTether({
  id: "arena-tether-stretch-later",
  eventKind: Tether,
  match: tethers,
  condition: (context: context) =>
    arenaSplit(context) && personalTether(context) && !context.state.calledTether,
  updateState: ({state}: context) => {...state, calledTether: true},
  delayMs: Fixed(100.0),
  guard: arenaSplit,
  task: arenaTask,
  postRun: ({event, state, world}: context) => {
    let stretch =
      Fight.latestPosition(world, event.sourceId)->Option.flatMap(position =>
        stretchDirection(position.x, position.y)
      )
    let key = Option.isNone(stretch) ? "tetherLater" : "tetherDirectionLater"
    let values = dict{"direction": stretch->Option.getOr("unknown")}
    {
      state: {...state, stretch: stretch->Null.fromOption},
      alerts: [authoredAlert(key, ~options={severity: Info, values})],
    }
  },
})

let arenaFireBreathLater = bindTether({
  id: "arena-fire-breath-later",
  eventKind: Tether,
  match: tethers,
  condition: ({state, world}: context) =>
    state.phase == ArenaSplit &&
    state.tethers->Array.length == 4 &&
    !state.calledBait &&
    Option.isSome(world.player.id) &&
    !Fight.hasTether(state, world.player),
  updateState: ({state}: context) => {...state, calledBait: true},
  delayMs: Fixed(100.0),
  guard: arenaSplit,
  task: arenaTask,
  alert: authoredAlert("fireBreathLater", ~options={severity: Info}),
})

let guidedArenaSplit = ({state}: guidedContext) => state.phase == ArenaSplit
let towerDelay = ({event}: guidedContext) => ReactionTiming.remaining(event.castTimeMs, 6000.0)
let expiresAt = (prefix, now, duration): guidance => {
  id: prefix ++ ":" ++ Float.toString(now),
  expiresAtMs: now +. duration,
}

let explosionTowers = bindPositionCast({
  id: "explosion-towers",
  eventKind: StartsUsing,
  match: {abilityId: One("B444"), source: "The Tyrant"},
  condition: guidedArenaSplit,
  guard: guidedArenaSplit,
  task: arenaTask,
  delayMs: Computed(towerDelay),
  capture: (context: guidedContext) =>
    expiresAt(
      "explosion-towers",
      context.nowMs,
      towerDelay(context) +. towerDurationMs(context.event.castTimeMs),
    ),
  suppressMs: Fixed(1000.0),
  request: ({state, world}: guidedContext) =>
    Fight.hasTether(state, world.player) && Option.isSome(state.stretch->Null.toOption)
      ? requestPlayer(world)
      : None,
  postRun: ({event, state, world, query, capture}: guidedContext) => {
    let hasTether = Fight.hasTether(state, world.player)
    let options: calloutOptions = {id: capture.id, expiresAtMs: capture.expiresAtMs}
    if Option.isSome(world.player.id) && !hasTether && state.tethers->Array.length == 4 {
      {alerts: [authoredAlert("baitTowers", ~options={...options, speechKey: "baitTowersSpeech"})]}
    } else {
      switch (hasTether, queriedPlayer(world, query), state.stretch->Null.toOption) {
      | (true, Some(player), Some(stretch)) =>
        let east = stretch->String.endsWith("E")
        let key = if player.x >= center == east {
          "sameTowers"
        } else if east {
          "eastTowers"
        } else {
          "westTowers"
        }
        {
          alerts: [
            authoredAlert(
              key,
              ~options={
                id: capture.id,
                durationMs: towerDurationMs(event.castTimeMs),
                speechKey: key ++ "Speech",
              },
            ),
          ],
        }
      | _ => {
          diagnostic: InsufficientEvidence,
          alerts: [authoredAlert("knockbackTowers", ~options)],
        }
      }
    }
  },
})

let puddleAlert = (key, capture: guidance, ~direction=?) => {
  let options: calloutOptions = {
    id: capture.id,
    durationMs: puddleDurationMs,
    speechKey: key ++ "Speech",
  }
  let options = switch direction {
  | Some(direction) => {...options, values: dict{"direction": direction}}
  | None => options
  }
  authoredAlert(key, ~options)
}
let fallback = (key, capture: guidance) =>
  authoredAlert(key, ~options={id: capture.id, expiresAtMs: capture.expiresAtMs})

let fireBreathPuddles = bindPositionMarker({
  id: "fire-breath-and-puddles",
  eventKind: HeadMarker,
  match: {markerId: One("00F4")},
  condition: ({state, event, world}: guidedContext) =>
    state.phase == ArenaSplit && world.player.matches(event.targetId),
  guard: guidedArenaSplit,
  task: arenaTask,
  capture: ({nowMs}: guidedContext) => expiresAt("fire-breath", nowMs, puddleDurationMs),
  request: ({state, world}: guidedContext) =>
    Option.isSome(state.meteorain->Null.toOption) ? requestPlayer(world) : None,
  postRun: ({state, world, query, capture}: guidedContext) => {
    let alert = switch (state.meteorain->Null.toOption, queriedPlayer(world, query)) {
    | (Some(pattern), Some(player)) =>
      let key = frontOfMeteorLines(player.x, pattern) ? "fireBreathFront" : "fireBreathBack"
      puddleAlert(key, capture)
    | _ => fallback("fireBreathFallback", capture)
    }
    {alerts: [alert]}
  },
})

let tetherBaitPuddles = bindPositionMarker({
  id: "tether-bait-puddles",
  eventKind: HeadMarker,
  match: {markerId: One("00F4")},
  condition: ({state, world}: guidedContext) =>
    state.phase == ArenaSplit && Fight.hasTether(state, world.player),
  guard: guidedArenaSplit,
  task: arenaTask,
  capture: ({nowMs}: guidedContext) => expiresAt("tether-puddles", nowMs, puddleDurationMs),
  suppressMs: Fixed(1000.0),
  request: ({state, world}: guidedContext) =>
    Option.isSome(state.meteorain->Null.toOption) && Option.isSome(state.stretch->Null.toOption)
      ? requestPlayer(world)
      : None,
  postRun: ({state, world, query, capture}: guidedContext) => {
    let alert = switch (
      state.meteorain->Null.toOption,
      queriedPlayer(world, query),
      state.stretch->Null.toOption,
    ) {
    | (Some(pattern), Some(player), Some(direction)) =>
      let key = frontOfMeteorLines(player.x, pattern) ? "tetherPuddlesFront" : "tetherPuddlesBack"
      puddleAlert(key, capture, ~direction)
    | _ => fallback("tetherPuddlesFallback", capture)
    }
    {alerts: [alert]}
  },
})

let arenaTethersReset_condition = arenaSplit
let arenaTethersReset_updateState = ({state}: context) => {
  ...state,
  meteorain: Null.null,
  stretch: Null.null,
  tethers: [],
  calledTether: false,
  calledBait: false,
}
let eclipticTetherStretch_condition = (context: context) =>
  context.state.phase == Ecliptic && personalTether(context)
let eclipticTetherStretch_postRun = ({event, world, context}: context): decision<state> =>
  switch Fight.latestPosition(world, event.sourceId)->Option.flatMap(Fight.bearingFromCenter) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(bearing) =>
    let steps = context.options.majesticMeteowrathTetherDir == "ccw" ? 3.0 : 5.0
    let direction = Fight.rotate8(Fight.direction8(bearing), steps)
    {
      alerts: [
        authoredAlert(
          "stretchTether",
          ~options={severity: Info, values: dict{"direction": direction}},
        ),
      ],
    }
  }

let rules = [
  bindMapEffect({
    id: "meteorain-map",
    eventKind: MapEffect,
    match: {flags: One("00200010"), location: Many(["16", "17"])},
    condition: meteorainMap_condition,
    updateState: meteorainMap_updateState,
  }),
  bindTether({
    id: "meteor-tethers-collect",
    eventKind: Tether,
    match: {id: Many(["0039", "00F9"])},
    condition: meteorTethersCollect_condition,
    updateState: meteorTethersCollect_updateState,
  }),
  arenaTetherStretchLater,
  arenaFireBreathLater,
  explosionTowers,
  fireBreathPuddles,
  tetherBaitPuddles,
  bindAbility({
    id: "arena-tethers-reset",
    eventKind: ActionEffect,
    match: {abilityId: One("B442"), source: "The Tyrant"},
    condition: arenaTethersReset_condition,
    suppressMs: Fixed(9999000.0),
    updateState: arenaTethersReset_updateState,
  }),
  bindTether({
    id: "ecliptic-tether-stretch",
    eventKind: Tether,
    match: {id: Many(["0039", "00F9"])},
    condition: eclipticTetherStretch_condition,
    suppressMs: Fixed(9999000.0),
    postRun: eclipticTetherStretch_postRun,
  }),
]
