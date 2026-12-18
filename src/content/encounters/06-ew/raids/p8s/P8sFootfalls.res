open EncounterDefinition
module Fight = P8sState
module Compass = Fight.Compass
type state = Fight.state
type context = Fight.context
let source = Fight.source
let center = Fight.center
let motionLabel = Fight.motionLabel
let executionKey = Fight.executionKey

let direction4 = CompassGeometry.direction4
let rotate8 = CompassGeometry.rotate8

let secondTorchDirection = (safe, direction) =>
  switch safe->Null.toOption {
  | Some(safe) if direction == "N" || direction == "S" =>
    Some((safe == "E") == (direction == "N") ? "left" : "right")
  | _ => None
  }

let jumpReminder = (state: state) =>
  switch (state.footfalls->Array.get(0), state.footfalls->Array.get(1)) {
  | (Some(first), Some(second)) =>
    let durationMs = 4000.0
    let info: calloutOptions = {severity: Info, durationMs}
    if state.trailblaze == 0 {
      let dir = second.direction
      let alert =
        first.motion == Fight.Crush
          ? authoredAlert("footfalls.wait", ~options={...info, values: dict{"dir": dir}})
          : authoredAlert(
              "footfalls.knockback-to",
              ~options={...info, values: dict{"dir1": first.direction, "dir2": dir}},
            )
      Some(alert)
    } else {
      switch (second.motion, secondTorchDirection(state.torchSide, second.direction)) {
      | (Fight.Impact, None) =>
        Some(
          authoredAlert(
            "footfalls.knockback",
            ~options={durationMs, values: dict{"dir": second.direction}},
          ),
        )
      | (Fight.Impact, Some(side)) =>
        Some(
          authoredAlert(
            "footfalls.knockback-side",
            ~options={durationMs, values: dict{"side": side}},
          ),
        )
      | (Fight.Crush, Some(side)) =>
        Some(authoredAlert("footfalls.run", ~options={...info, values: dict{"side": side}}))
      | (Fight.Crush, None) => None
      }
    }
  | _ => None
  }

let startBait = ({state, event}: context): decision<state> => {
  let groups = event.abilityId == "7917"
  let concept = groups ? "healerGroups" : "partnerStacks"
  {
    state: {
      ...state,
      footfallsConcept: Null.make(concept),
      trailblaze: 0,
      footfalls: [],
      footfallsKey: Null.null,
      torchSide: Null.null,
    },
    alerts: [
      authoredAlert(
        groups ? "global.healerGroups" : "partnerStacks",
        ~options={severity: Info, durationMs: 12000.0},
      ),
    ],
  }
}

let newJump = ({state, event}: context) =>
  state.footfalls->Array.length < 2 &&
    state.footfallsKey->Null.toOption != Some(executionKey(event))

let rememberJump = ({state, event}: context): decision<state> => {
  let snapshot = event.targetSnapshot
  let bearing = switch (Compass.measured(snapshot.x), Compass.measured(snapshot.y)) {
  | (Some(x), Some(y)) => Compass.bearingRadians(center, {x, y})
  | _ => None
  }
  switch bearing {
  | None => {}
  | Some(bearing) =>
    let motion = event.abilityId == "793C" ? Fight.Impact : Fight.Crush
    let jump = direction4(bearing)
    let direction = motion == Fight.Crush ? rotate8(jump, 4.0) : jump
    let first = switch state.footfallsConcept->Null.toOption {
    | Some(concept) if state.footfalls->Array.length == 0 => [
        authoredAlert(
          "footfalls.first",
          ~options={
            severity: Info,
            durationMs: 9000.0,
            values: dict{"dir": direction, "concept": concept},
          },
        ),
      ]
    | _ => []
    }
    {
      state: {
        ...state,
        footfalls: state.footfalls->Array.concat([{direction, motion}]),
        footfallsKey: Null.make(executionKey(event)),
      },
      alerts: first,
    }
  }
}

let secondJump = ({state}: context) => state.trailblaze == 1
let warnFollow = ({state}: context): decision<state> => {
  let alerts = switch state.footfalls->Array.get(1) {
  | Some(second) => [
      authoredAlert(
        "footfalls.follow",
        ~options={
          severity: Info,
          durationMs: 3900.0,
          values: dict{"dir": second.direction, "motion": motionLabel(second.motion)},
        },
      ),
    ]
  | None => []
  }
  {alerts: alerts}
}

let castDuration = ({event}: context) => event.castTimeMs
let inDoorPhase = ({state}: context) => !state.final
let remind = ({state}: context): decision<state> => {
  let alerts = jumpReminder(state)->Option.mapOr([], alert => [alert])
  {state: {...state, trailblaze: state.trailblaze + 1}, alerts}
}

let rules = [
  bindAbility({
    id: "footfalls-bait",
    eventKind: StartsUsing,
    match: {abilityId: Many(["7916", "7917"]), source},
    postRun: startBait,
  }),
  bindAbility({
    id: "footfalls-jump",
    eventKind: ActionEffect,
    match: {abilityId: Many(["793C", "793D"]), source},
    condition: newJump,
    postRun: rememberJump,
  }),
  bindAbility({
    id: "footfalls-next",
    eventKind: StartsUsing,
    match: {abilityId: Many(["7106", "7107"]), source},
    condition: secondJump,
    postRun: warnFollow,
  }),
  bindAbility({
    id: "footfalls-reminder",
    eventKind: StartsUsing,
    match: {abilityId: One("793E"), source},
    delayMs: Computed(castDuration),
    guard: inDoorPhase,
    postRun: remind,
  }),
]
