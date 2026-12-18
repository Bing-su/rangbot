open EncounterDefinition
open! SouthHornState
module Rules = SouthHornRules
module Pattern = SouthMarblePatterns

let diveEvidenceMs = 750.0
let markWater = "0017"
let noDive = ({state}: context) => state.marble.dive->Null.toOption->Option.isNone

let draconiformDirection = (marble: marble) =>
  switch marble.rain->Null.toOption {
  | None => None
  | Some(rain) if rain < 6 => marble.side->Null.toOption->Option.map(sideKey)
  | Some(_) =>
    marble.clock->Null.toOption->Option.map(clock => axisKey(Pattern.firstTwisterAxis(clock)))
  }

let motionRows = [
  "marble-dragon/opening/draconiform-motion-500253",
  "marble-dragon/opening/draconiform-motion-500460",
  "marble-dragon/p1-end/draconiform-motion-502863",
  "marble-dragon/adds/draconiform-motion-507412",
  "marble-dragon/p3-crosses/draconiform-motion-508925",
  "marble-dragon/p3-end/draconiform-motion-509925",
  "marble-dragon/p4-crosses/draconiform-motion-511133",
  "marble-dragon/p4-circles/draconiform-motion-513130",
]
let baitCue = {kind: TimelineCue, eventId: Many(motionRows), beforeMs: 6300.0}
let baitUnknown = bindTimelineCue({
  id: "marble-cleave-bait",
  on: baitCue,
  condition: ({state}: timelineContext<state>) =>
    state->Option.flatMap(state => draconiformDirection(state.marble))->Option.isNone,
  alert: authoredAlert("marbleBaitCleave"),
})
let baitDirections = ["E", "W", "northSouth", "eastWest"]->Array.map(direction =>
  bindTimelineCue({
    id: "marble-cleave-bait-" ++ String.toLowerCase(direction),
    on: baitCue,
    condition: ({state}: timelineContext<state>) =>
      state->Option.flatMap(state => draconiformDirection(state.marble)) == Some(direction),
    alert: authoredAlert("marbleBaitThen." ++ direction),
  })
)

let edgeDirection = point =>
  // A position near the arena center may still be from before the move.
  if Compass.distance2d(marbleCenter, point) < 10.0 {
    Null.null
  } else {
    Compass.bearingRadians(marbleCenter, point)->Option.map(direction8)->Null.fromOption
  }

let opposite = direction => dict{"first": direction, "second": rotate8(direction, 4.0)}
let diveDirection = (marble: marble) =>
  marble.dive->Null.toOption->Option.flatMap(dive => dive.direction->Null.toOption)
let towerGroup = direction =>
  switch direction {
  | None => "unknown"
  | Some(dir) => isCardinal(dir) ? "intercardinal" : "cardinal"
  }

type activeDive = {startedAt: float}
let marbleFrigidDive_updateState = ({nowMs, state, event}: captured<activeDive>) => {
  let {x, y} = event.sourceSnapshot
  let direction = Input.point(x, y)->Option.mapOr(Null.null, edgeDirection)
  {...state, marble: {...state.marble, dive: Null.make({startedAt: nowMs, direction})}}
}
let marbleFrigidDive_capture = ({nowMs}: captured<activeDive>): activeDive => {startedAt: nowMs}
let marbleFrigidDive_guard = ({state, capture}: captured<activeDive>) =>
  state.marble.dive->Null.toOption->Option.map(dive => dive.startedAt) == Some(capture.startedAt)
let marbleFrigidDive_request = ({event, state, nowMs}: captured<activeDive>) =>
  switch state.marble.dive->Null.toOption {
  | Some(dive) if dive.direction->Null.toOption->Option.isNone =>
    Some(
      PositionQueryFields.actors({
        actorIds: [event.sourceId],
        notBeforeMs: nowMs,
        maxAgeMs: diveEvidenceMs,
        timeoutMs: diveEvidenceMs,
      }),
    )
  | _ => None
  }
let marbleFrigidDive_postRun = ({state, query, capture}: captured<activeDive>): decision<state> => {
  let sample =
    PositionQueryFields.positions(query)->Option.flatMap(samples => samples->Array.get(0))
  let direction = switch sample {
  | Some({x, y}) => edgeDirection({x, y})
  | None => diveDirection(state.marble)->Null.fromOption
  }
  let alert = switch direction->Null.toOption {
  | None => authoredAlert("marbleDiveThenTowers")
  | Some(direction) =>
    authoredAlert("marbleDiveAxisThenTowers", ~options={values: opposite(direction)})
  }
  {
    state: {
      ...state,
      marble: {...state.marble, dive: Null.make({startedAt: capture.startedAt, direction})},
    },
    alerts: [alert],
  }
}

type queuedDive = {startedAt: Null.t<float>}
let marbleFrigidDiveClear_condition = ({state}: captured<queuedDive>) =>
  state.marble.dive->Null.toOption->Option.isSome
let marbleFrigidDiveClear_capture = ({state}: captured<queuedDive>): queuedDive => {
  startedAt: state.marble.dive->Null.toOption->Option.map(dive => dive.startedAt)->Null.fromOption,
}
let marbleFrigidDiveClear_guard = ({state, capture}: captured<queuedDive>) =>
  state.marble.dive->Null.toOption->Option.map(dive => dive.startedAt) ==
    capture.startedAt->Null.toOption && state.marble.dive->Null.toOption->Option.isSome
let marbleFrigidDiveClear_postRun = ({state}: captured<queuedDive>): decision<state> => {
  state: {...state, marble: {...state.marble, dive: Null.null}},
}

let arrangedTowers = point =>
  switch point {
  | Some({Compass.x: x, y}) =>
    if Compass.absolute(x +. 331.0) < 1.0 || Compass.absolute(x +. 343.0) < 1.0 {
      "vertical"
    } else if Compass.absolute(y -. 151.0) < 1.0 || Compass.absolute(y -. 163.0) < 1.0 {
      "horizontal"
    } else {
      "unknown"
    }
  | None => "unknown"
  }

let marbleRoomSeal_updateState = ({state}: context) => {
  ...state,
  marble: {...initialMarble(), rain: Null.make(0)},
}
let enterPhase = rain =>
  ({state}: context) => {
    ...state,
    marble: {...state.marble, rain: Null.make(rain), tankbusterActive: true},
  }
let marbleImitationStar_updateState = ({state}: context) => {
  ...state,
  marble: {...state.marble, tankbusterActive: true},
}
let marbleDraconiformMotion_postRun = ({state}: context): decision<state> => {
  let key =
    draconiformDirection(state.marble)->Option.mapOr("global.sides", dir => "marbleSide." ++ dir)
  {state: {...state, marble: {...state.marble, side: Null.null}}, alerts: [authoredAlert(key)]}
}
let marbleDreadDelugeTargets_condition = ({event, state}: context) =>
  state.marble.tankbusterActive &&
  state.marble.delugeTargets->Array.length < 6 &&
  !(state.marble.delugeTargets->Array.includes(event.targetId))
let marbleDreadDelugeTargets_postRun = ({event, state, world}: context): decision<state> => {
  let delugeTargets = state.marble.delugeTargets->Array.concat([event.targetId])
  let next = {...state, marble: {...state.marble, delugeTargets}}
  if delugeTargets->Array.length < 6 {
    {state: next}
  } else if delugeTargets->Array.some(world.player.matches) {
    {state: next, alerts: [authoredAlert("marbleDelugeSelf")]}
  } else {
    let severity = world.player.isRole("tank") || world.player.isRole("healer") ? Alert : Info
    {state: next, alerts: [authoredAlert("marbleDeluge", ~options={severity: severity})]}
  }
}
let marbleDreadDelugeClear_updateState = ({state}: context) => {
  ...state,
  marble: {...state.marble, delugeTargets: []},
}
let marbleFirstDiveTowers_postRun = ({state}: context): decision<state> =>
  switch diveDirection(state.marble) {
  | None => Rules.alert("marbleDiveTowersUnknown")
  | Some(direction) =>
    let values = Input.collect(opposite(direction), "towers", towerGroup(Some(direction)))
    {alerts: [authoredAlert("marbleAxisThenTowers", ~options={values: values})]}
  }
let marbleSecondDiveTowers_condition = context => !noDive(context)
let marbleSecondDiveTowers_postRun = ({state}: context) =>
  Rules.alert("marbleTowerGroup." ++ towerGroup(diveDirection(state.marble)))
let waterTarget = ({state} as context: context) => state.marble.tankbusterActive && you(context)
let marbleWickedWater_updateState = ({state}: context) => {
  ...state,
  marble: {...state.marble, wickedWater: true},
}
let marbleGelidGaol_condition = ({state}: context) => !state.marble.wickedWater
let marbleRainSixSevenTowers_postRun = ({event, state}: context): decision<state> => {
  let arrangement = arrangedTowers(Input.point(event.x, event.y))
  switch state.marble.clock->Null.toOption {
  | None => Rules.alert("marbleTowerLayout." ++ arrangement)
  | Some(clock) =>
    let values = dict{"arrangement": arrangement, "axis": axisKey(Pattern.nextTwisterAxis(clock))}
    {alerts: [authoredAlert("marbleTowersThenAxis", ~options={values: values})]}
  }
}
let marbleRainSixSevenSafeSpots_postRun = ({state}: context) =>
  state.marble.clock
  ->Null.toOption
  ->Option.map(clock => Rules.alert("marbleAxis." ++ axisKey(Pattern.nextTwisterAxis(clock))))

let rules =
  [
    bindSystemLog({
      id: "marble-room-seal",
      eventKind: SystemLogMessage,
      match: {id: One("7DC"), param1: One("1452")},
      updateState: marbleRoomSeal_updateState,
    }),
    bindAbility({
      id: "marble-add-phase-anchor",
      eventKind: ActionEffect,
      match: {source: marbleDragon, abilityId: One("76D3")},
      suppressMs: Fixed(1000.0),
      updateState: enterPhase(2),
    }),
    bindAbility({
      id: "marble-wicked-water-phase-anchor",
      eventKind: StartsUsing,
      match: {source: marbleDragon, abilityId: One("77E7")},
      suppressMs: Fixed(1000.0),
      updateState: enterPhase(4),
    }),
    bindAbility({
      id: "marble-wicked-water-hit-anchor",
      eventKind: ActionEffect,
      match: {source: marbleDragon, abilityId: One("77E7")},
      suppressMs: Fixed(1000.0),
      updateState: enterPhase(4),
    }),
  ]
  ->Array.concat(SouthMarbleRain.rules)
  ->Array.concat([
    bindAbility({
      id: "marble-imitation-star",
      eventKind: StartsUsing,
      match: {source: marbleDragon, abilityId: One("77F1")},
      updateState: marbleImitationStar_updateState,
      alert: authoredAlert("marbleBleedAoe", ~options={severity: Info}),
    }),
    baitUnknown,
  ])
  ->Array.concat(baitDirections)
  ->Array.concat([
    bindAbility({
      id: "marble-draconiform-motion",
      eventKind: StartsUsing,
      match: {source: marbleDragon, abilityId: One("77C1")},
      postRun: marbleDraconiformMotion_postRun,
    }),
    bindMarker({
      id: "marble-dread-deluge-targets",
      eventKind: HeadMarker,
      match: {markerId: One("00DA")},
      condition: marbleDreadDelugeTargets_condition,
      postRun: marbleDreadDelugeTargets_postRun,
    }),
    bindAbility({
      id: "marble-dread-deluge-clear",
      eventKind: ActionEffect,
      match: {source: marbleDragon, abilityId: One("77F0")},
      updateState: marbleDreadDelugeClear_updateState,
    }),
    bindPositionCast({
      id: "marble-frigid-dive",
      eventKind: ActionEffect,
      match: {source: marbleDragon, abilityId: One("7795")},
      suppressMs: Fixed(1000.0),
      updateState: marbleFrigidDive_updateState,
      capture: marbleFrigidDive_capture,
      guard: marbleFrigidDive_guard,
      request: marbleFrigidDive_request,
      postRun: marbleFrigidDive_postRun,
    }),
    bindAbility({
      id: "marble-first-dive-towers",
      eventKind: StartsUsing,
      match: {source: marbleDragon, abilityId: One("93BB")},
      delayMs: Computed(Rules.beforeCastEnds(0.0)),
      postRun: marbleFirstDiveTowers_postRun,
    }),
    bindAbility({
      id: "marble-second-dive-towers",
      eventKind: StartsUsing,
      match: {source: marbleDragon, abilityId: One("7614")},
      condition: marbleSecondDiveTowers_condition,
      delayMs: Computed(Rules.beforeCastEnds(0.0)),
      suppressMs: Fixed(1000.0),
      postRun: marbleSecondDiveTowers_postRun,
    }),
    bindPositionCast({
      id: "marble-frigid-dive-clear",
      eventKind: ActionEffect,
      match: {source: marbleDragon, abilityId: One("7615")},
      condition: marbleFrigidDiveClear_condition,
      suppressMs: Fixed(1000.0),
      delayMs: Fixed(1000.0),
      capture: marbleFrigidDiveClear_capture,
      guard: marbleFrigidDiveClear_guard,
      postRun: marbleFrigidDiveClear_postRun,
    }),
    bindAbility({
      id: "marble-lifeless-legacy",
      eventKind: StartsUsing,
      match: {source: marbleDragon, abilityId: One("7798")},
      delayMs: Computed(ReactionTiming.beforeCastEnds(7000.0)),
      response: bigAoe(),
    }),
    bindMarker({
      id: "marble-wicked-water",
      eventKind: HeadMarker,
      match: {markerId: One("0017")},
      condition: waterTarget,
      updateState: marbleWickedWater_updateState,
      alert: authoredAlert("marbleWickedWater", ~options={durationMs: 20000.0, severity: Info}),
    }),
    bindMarker({
      id: "marble-wicked-water-reminder",
      eventKind: HeadMarker,
      match: {markerId: One("0017")},
      condition: waterTarget,
      delayMs: Fixed(20000.0),
      alert: authoredAlert("marbleTakeIceHit"),
    }),
    bindEffect({
      id: "marble-gelid-gaol",
      eventKind: GainsEffect,
      match: {effectId: One("10EF")},
      condition: marbleGelidGaol_condition,
      suppressMs: Fixed(47000.0),
      alert: authoredAlert("marbleBreakGaols"),
    }),
    bindCastExtra({
      id: "marble-rain-six-seven-towers",
      eventKind: StartsUsingExtra,
      match: {id: One("A716")},
      condition: noDive,
      suppressMs: Fixed(1000.0),
      postRun: marbleRainSixSevenTowers_postRun,
    }),
    bindAbilityDecision({
      id: "marble-rain-six-seven-safe-spots",
      eventKind: StartsUsing,
      match: {source: marbleDragon, abilityId: One("7615")},
      condition: noDive,
      delayMs: Computed(Rules.beforeCastEnds(0.0)),
      suppressMs: Fixed(1000.0),
      postRun: marbleRainSixSevenSafeSpots_postRun,
    }),
  ])
