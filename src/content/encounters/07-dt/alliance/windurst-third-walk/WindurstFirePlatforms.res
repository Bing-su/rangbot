open EncounterDefinition
module Data = WindurstState
module Observations = ActorPositionEvidence
module Positions = PositionQueryFields
module Geometry = CompassGeometry

type state = Data.state
type positionPlayer = {id: option<string>, matches: string => bool}
type world = {player: positionPlayer, actorPosition: Observations.read}
type platformContext = {
  event: targetEvent,
  world: world,
  query: option<Positions.outcome>,
  state: state,
  nowMs: float,
}
type coordinates = {abilityId: string, x?: Geometry.logCoordinate, y?: Geometry.logCoordinate}
type platformCast = {state: state, event: coordinates}
type tether = {sourceId: string, targetId: string}
type routeContext = {state: state, event: tether, world: world}
external bindQueriedCast: positionRule<
  abilityEvent,
  castMatch,
  platformContext,
  state,
  option<decision<state>>,
  unit,
> => trigger = "%identity"
external bindQueriedEffect: positionRule<
  effectEvent,
  effectMatch,
  platformContext,
  state,
  option<decision<state>>,
  unit,
> => trigger = "%identity"

let info = Data.info
let shantotto = Data.shantotto
let fireMatch: castMatch = {abilityId: Many(["C419", "C41A"]), source: shantotto}
@module("#src/content/Responses.res.js")
external isPersonalTarget: platformContext => bool = "isYou"

let platformAt = (x, y) => {
  if y > -818.0 {
    Null.make(0)
  } else if y == -818.0 || x == -820.0 {
    Null.null
  } else {
    Null.make(x < -820.0 ? 1 : 2)
  }
}

let afterBlizzard = (state: state) => {
  ...state,
  fireSequenceLength: Null.make(6),
  leyLineActive: false,
  fireCount: Null.null,
  fireDirections: [],
}

let platformRequest = ({state, world}: platformContext) =>
  world.player.id->Option.map(id =>
    Positions.actors({
      actorIds: [id],
      maxAgeMs: 500.0,
      timeoutMs: 1000.0,
      notBeforeMs: state.platformChangedAtMs->Null.toOption->Option.getOr(0.0),
    })
  )

let storePlatform = ({state, world, query}: platformContext): option<decision<state>> => {
  let player =
    query
    ->Positions.positions
    ->Option.flatMap(samples => samples->Array.find(sample => world.player.matches(sample.actorId)))
  switch player {
  | None => None
  | Some(player) =>
    let stale =
      state.platformChangedAtMs
      ->Null.toOption
      ->Option.mapOr(false, threshold => player.sampledAtMs < threshold)
    stale ? None : Some({state: {...state, platform: platformAt(player.x, player.y)}})
  }
}

let onPlatform = ({state, event}: platformCast) =>
  switch (state.platform->Null.toOption, Geometry.measured(event.x), Geometry.measured(event.y)) {
  | (Some(_), Some(x), Some(y)) => state.platform == platformAt(x, y)
  | _ => false
  }

let bearingFrom = (from: Observations.position, to: Observations.position) =>
  Geometry.bearingRadians({x: from.x, y: from.y}, {x: to.x, y: to.y})

let noteRoute = ({event, state, world}: routeContext): decision<state> => {
  let from = Observations.available(world.actorPosition, event.sourceId, 30000.0)
  let to = Observations.available(world.actorPosition, event.targetId, 30000.0)
  let direction = switch (from, to) {
  | (Some(from), Some(to)) => bearingFrom(from, to)->Option.map(CompassGeometry.direction4)
  | _ => None
  }
  let state = {
    ...state,
    fireDirections: state.fireDirections->Array.concat([Null.fromOption(direction)]),
  }
  switch direction {
  | None => {state, diagnostic: InsufficientEvidence}
  | Some(_) => {state: state}
  }
}

let fireCount = ({event, state}: Data.castContext) => {
  if event.abilityId == "C419" {
    {...state, fireCount: Null.make(1)}
  } else {
    switch state.fireCount->Null.toOption {
    | None => state
    | Some(count) => {...state, fireCount: Null.make(count + 1)}
    }
  }
}

let hasRemainingFire = ({state}: Data.context) =>
  switch (state.fireCount->Null.toOption, state.fireSequenceLength->Null.toOption) {
  | (Some(count), Some(length)) => count < length
  | _ => true
  }

let announceNextFire = ({state}: Data.context): decision<state> => {
  // Both known game patterns continue after their first three hits.
  let count = state.fireCount->Null.toOption
  let length = state.fireSequenceLength->Null.toOption
  let general = switch (count, length) {
  | (None, _) => true
  | (Some(count), None) => count >= 4
  | _ => false
  }
  if general {
    {alerts: [authoredAlert("avoidFire", ~options=info)]}
  } else {
    let direction = state.fireDirections->Array.get(0)->Option.flatMap(Null.toOption)
    let cue = switch direction {
    | None => authoredAlert("nextCircle", ~options=info)
    | Some(direction) =>
      authoredAlert("fireDirection", ~options={...info, values: dict{"direction": direction}})
    }
    {
      state: {...state, fireDirections: state.fireDirections->Array.slice(~start=1)},
      alerts: [cue],
    }
  }
}

let recoverBlizzard = ({state}: Data.context) => afterBlizzard(state)

let rules = [
  bindSystemLog({
    id: "shantotto-opening",
    eventKind: SystemLogMessage,
    match: {id: One("7DC"), param1: One("1594")},
    updateState: ({state}: Data.context) => {...state, fireSequenceLength: Null.make(4)},
  }),
  bindAbility({
    id: "shockwave-recovery",
    eventKind: ActionEffect,
    match: {abilityId: One("C40B"), source: shantotto},
    updateState: recoverBlizzard,
  }),
  bindAbility({
    id: "ley-line-start",
    eventKind: StartsUsing,
    match: {abilityId: One("C418"), source: shantotto},
    updateState: ({state}: Data.context) => {
      ...state,
      leyLineActive: true,
      fireCount: Null.make(0),
      fireDirections: [],
    },
  }),
  bindTether({
    id: "ley-line-route",
    eventKind: Tether,
    match: {id: Many(["017F", "0180"])},
    condition: ({state}: routeContext) => state.leyLineActive,
    postRun: noteRoute,
  }),
  bindAbility({
    id: "fire-count",
    eventKind: StartsUsing,
    match: fireMatch,
    updateState: fireCount,
  }),
  bindAbility({
    id: "fire-next-circle",
    eventKind: ActionEffect,
    match: fireMatch,
    condition: hasRemainingFire,
    suppressMs: Fixed(1000.0),
    postRun: announceNextFire,
  }),
  bindAbility({
    id: "blizzard-recovery",
    eventKind: ActionEffect,
    match: {abilityId: One("C41B"), source: shantotto},
    updateState: recoverBlizzard,
  }),
  bindAbility({
    id: "localized-blizzard",
    eventKind: ActionEffect,
    match: {abilityId: One("C41A"), source: shantotto},
    condition: ({state}: Data.context) =>
      state.fireSequenceLength != Null.null && state.fireCount == state.fireSequenceLength,
    suppressMs: Fixed(1000.0),
    delayMs: Fixed(500.0),
    postRun: ({state}: Data.context) => {
      state: afterBlizzard(state),
      alerts: [authoredAlert("global.getOut")],
    },
  }),
  bindQueriedCast({
    id: "first-platform",
    eventKind: ActionEffect,
    match: {abilityId: One("C4A7"), source: Data.promathia},
    request: platformRequest,
    postRun: storePlatform,
  }),
  bindQueriedEffect({
    id: "later-platform",
    eventKind: GainsEffect,
    match: {effectId: One("A12")},
    condition: isPersonalTarget,
    updateState: ({state, nowMs}: platformContext) => {
      ...state,
      platform: Null.null,
      platformChangedAtMs: Null.make(nowMs),
    },
    delayMs: Fixed(500.0),
    request: platformRequest,
    postRun: storePlatform,
  }),
  bindAbility({
    id: "thinker-platform",
    eventKind: StartsUsing,
    match: {abilityId: Many(["C4B0", "C4B1"]), source: "Empty Thinker"},
    condition: onPlatform,
    suppressMs: Fixed(5000.0),
    postRun: ({event}: platformCast) => {
      let key = event.abilityId == "C4B0" ? "global.clockwise" : "global.counterclockwise"
      {alerts: [authoredAlert(key, ~options=info)]}
    },
  }),
  bindAbility({
    id: "weeper-platform",
    eventKind: StartsUsing,
    match: {abilityId: One("C4B3"), source: "Empty Weeper"},
    condition: onPlatform,
    suppressMs: Fixed(5000.0),
    alert: authoredAlert("safeCorner", ~options=info),
  }),
  bindAbility({
    id: "wanderer-platform",
    eventKind: StartsUsing,
    match: {abilityId: One("C4AF"), source: "Empty Wanderer"},
    condition: onPlatform,
    suppressMs: Fixed(5000.0),
    alert: authoredAlert("dodgeTwoOne", ~options=info),
  }),
]
