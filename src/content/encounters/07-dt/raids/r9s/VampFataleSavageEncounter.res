open EncounterDefinition
module Fight = VampFataleSavageState
type state = Fight.state
type context = Fight.context
module Compass = CompassGeometry

let initialState = Fight.initialState
let batTriggers = VampFataleSavageBats.rules
let halfMoonTriggers = VampFataleSavageCoffins.rules

let localTarget = ({event, world}: context) => world.player.matches(event.targetId)
let satisfiedCounter_updateState = ({event, state}: context) => {
  ...state,
  satisfiedCount: Fight.parseInt(event.count, 16),
}
let headmarkerTankbuster_postRun = ({state}: context): decision<state> => {
  alerts: [authoredAlert(state.satisfiedCount >= 8.0 ? "bigTankCleave" : "global.tankCleaveOnYou")],
}

let flailDirection = (point: Compass.point) =>
  if point.x == 100.0 && point.y == 100.0 {
    "unknown"
  } else {
    let bearing = Compass.pi /. 4.0 +. Compass.atan2(point.x -. 100.0, point.y -. 100.0)
    let index = Float.mod(Compass.round(2.0 -. 2.0 *. bearing /. Compass.pi), 4.0)
    Compass.directionAtOption(["NE", "SE", "SW", "NW"], index)->Option.getOr("unknown")
  }

let plummet_postRun = ({event, state}: context): decision<state> => {
  let point: Compass.point = {x: event.x, y: event.y}
  switch state.flails->Array.get(0) {
  | None => {state: {...state, flails: [point]}}
  | Some(first) =>
    let distance = (point: Compass.point) =>
      Compass.absolute(point.y -. 100.0) < 10.0 ? "near" : "far"
    let values = dict{
      "first": flailDirection(first),
      "second": flailDirection(point),
      "distance1": distance(first),
      "distance2": distance(point),
    }
    {
      state: {...state, flails: []},
      alerts: [authoredAlert("flails", ~options={severity: Info, values})],
    }
  }
}

let hellAwaitsGain_updateState = ({state, nowMs}: context) => {
  ...state,
  // The effect loss follows the third cast. The warning window ends earlier.
  hellAwaitsAvoidUntilMs: Null.make(nowMs +. 13000.0),
}
let hellAwaits = (normal, avoid) =>
  ({state, nowMs, world}: context): decision<state> => {
    let key = switch state.hellAwaitsAvoidUntilMs->Null.toOption {
    | Some(until) if nowMs < until => avoid
    | Some(_) => normal
    | None if Option.isNone(world.player.id) || Option.isNone(world.combatStart()) =>
      normal ++ "Unknown"
    | None => normal
    }
    {alerts: [authoredAlert(key, ~options={severity: Info})]}
  }
let ultrasonicSpread_postRun = hellAwaits("rolePositions", "avoidRolePositions")
let ultrasonicAmp_postRun = hellAwaits("stack", "avoidStack")

let rules =
  [
    bindAbility({
      id: "raidwide",
      eventKind: StartsUsing,
      match: {abilityId: Many(["B384", "B340"]), source: "Vamp Fatale"},
      response: aoe(),
    }),
    bindEffect({
      id: "satisfied-counter",
      eventKind: GainsEffect,
      match: {effectId: One("1277")},
      updateState: satisfiedCounter_updateState,
    }),
    bindMarker({
      id: "headmarker-tankbuster",
      eventKind: HeadMarker,
      match: {markerId: One("01D4")},
      condition: localTarget,
      postRun: headmarkerTankbuster_postRun,
    }),
    bindAbility({
      id: "vamp-stomp",
      eventKind: StartsUsing,
      match: {abilityId: One("B34A"), source: "Vamp Fatale"},
      alert: authoredAlert("global.getOut"),
    }),
    bindMarker({
      id: "headmarker-party-multi-stack",
      eventKind: HeadMarker,
      match: {markerId: One("0131")},
      response: stack(),
    }),
  ]
  ->Array.concat(batTriggers)
  ->Array.concat([
    bindAbility({
      id: "heavy-raidwide",
      eventKind: StartsUsing,
      match: {abilityId: Many(["B333", "B33E", "B344", "B341"]), source: "Vamp Fatale"},
      response: bigAoe(),
    }),
  ])
  ->Array.concat(halfMoonTriggers)
  ->Array.concat([
    bindMarker({
      id: "headmarker-aetherletting",
      eventKind: HeadMarker,
      match: {markerId: One("028C")},
      condition: localTarget,
      alert: authoredAlert("aetherlettingOnYou", ~options={severity: Info}),
    }),
    bindCastExtra({
      id: "plummet",
      eventKind: StartsUsingExtra,
      match: {id: One("B38B")},
      postRun: plummet_postRun,
    }),
    bindEffect({
      id: "hell-awaits-gain",
      eventKind: GainsEffect,
      match: {effectId: One("127A")},
      condition: localTarget,
      updateState: hellAwaitsGain_updateState,
    }),
    bindAbility({
      id: "ultrasonic-spread",
      eventKind: StartsUsing,
      match: {abilityId: One("B39C"), source: "Vamp Fatale"},
      postRun: ultrasonicSpread_postRun,
    }),
    bindAbility({
      id: "ultrasonic-amp",
      eventKind: StartsUsing,
      match: {abilityId: One("B39D"), source: "Vamp Fatale"},
      postRun: ultrasonicAmp_postRun,
    }),
    bindAbility({
      id: "undead-deathmatch",
      eventKind: StartsUsing,
      match: {abilityId: One("B3A0"), source: "Vamp Fatale"},
      alert: authoredAlert("global.getTowers"),
    }),
  ])

let encounter = define({
  id: "dt-raid-r9s",
  zoneId: Zone("529"),
  resetOn: [actorControlReset(One("4000000F"))],
  initialState,
  triggers: rules,
})
