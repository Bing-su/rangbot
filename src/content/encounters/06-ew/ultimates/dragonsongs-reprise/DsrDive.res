open EncounterDefinition
open! DsrState
module Rules = DsrRules

let directions = Many(["AC3", "AC4", "AC5"])
let darkJumps = {abilityId: Many(["670E", "670F", "6710"]), source: nidhogg}
let positions1and3: array<side> = [West, Middle, East]
let positions2: array<side> = [West, East]

let arrowGroup = durationMs =>
  if durationMs < 15000.0 {
    1
  } else if durationMs < 25000.0 {
    2
  } else {
    3
  }

let hasArrows = (state: state, number) =>
  state.dives->Dict.valuesToArray->Array.some(dive => dive.arrowGroup == Some(number))
let mine = ({state, world}: context) =>
  world.player.id->Option.flatMap(id => state.dives->Dict.get(id))
let prior = (previousDive, world: Input.world) =>
  world.player.id->Option.flatMap(id => previousDive->Dict.get(id))

let inOutOnly = (inOut, severity, ~durationMs=3000.0, ()) =>
  switch inOut {
  | Unknown => []
  | In | Out =>
    let key = inOut == In ? "global.getIn" : "global.getOut"
    [authoredAlert(key, ~options={severity, durationMs})]
  }

let gnashLashKey = (state, own: option<dive>, previous, wave) =>
  switch own {
  | Some(dive) =>
    switch (dive.number, dive.direction) {
    | (Some(1), _) if wave == 2 && (previous == Some(East) || previous == Some(West)) =>
      Some("baitStackInOut")
    | (Some(number), _) if (wave == 1 && number != 1) || (wave == 2 && number != 3) =>
      Some("stackInOut")
    | (Some(number), Some(direction)) if number != 2 =>
      let prefix = if !hasArrows(state, number) {
        "circles"
      } else {
        switch direction {
        | Circle => "south"
        | Up => "upArrow"
        | Down => "downArrow"
        }
      }
      Some(prefix ++ "Dive" ++ Int.toString(number))
    | _ => None
    }
  | _ => None
  }

let followupKey = (state: state, own: option<dive>, previous) => {
  let number = own->Option.flatMap(dive => dive.number)
  // The observed wheel cast gives the pending Eye cycle even when hit packets arrive out of order.
  switch (state.pendingEye, number, previous) {
  | (2, Some(2), _) | (2, Some(1), Some(Middle)) | (1, Some(3), _) => Some("inOutAndBait")
  | (1, Some(2), _) =>
    switch own->Option.flatMap(dive => dive.direction) {
    | Some(_) if !hasArrows(state, 2) => Some("circlesDive2")
    | Some(Up) => Some("upArrowDive2")
    | Some(Down) => Some("downArrowDive2")
    | _ => None
    }
  | _ => None
  }
}

let soakTowerKey = (state, own: dive, wave, previous) =>
  switch (wave, own.number, previous) {
  | (1, Some(3), _) =>
    switch own.direction {
    | Some(Circle) => Some(hasArrows(state, 3) ? "southTower1" : "circleTowers1")
    | Some(Up) => Some("upArrowTower1")
    | Some(Down) => Some("downArrowTower1")
    | None => Some("unknownTower")
    }
  | (2, Some(3), _) => None
  | (2, Some(1), Some(Middle)) => Some("southTower3")
  | (2, Some(2), Some(West)) => Some("westTower3")
  | (2, Some(2), Some(East)) => Some("eastTower3")
  | (2, Some(2), _) | (2, _, None) => Some("unknownTower")
  | _ => None
  }

let onNidhogg = ({state}: context) => state.phase == Nidhogg
let mineNumber = context => mine(context)->Option.flatMap(dive => dive.number)
let updateDive = (state: state, id, update) => {
  let dive = state.dives->Dict.get(id)->Option.getOr({})
  {...state, dives: Input.collect(state.dives, id, update(dive))}
}
let numberValues = num => dict{"num": Numeric(Int.toFloat(num))}
let diveNumbers_postRun = ({state, event, world} as context: context): Rules.decision => {
  let number = switch markerId(context) {
  | Some(319.0) => Some(1)
  | Some(320.0) => Some(2)
  | Some(321.0) => Some(3)
  | _ => None
  }
  switch number {
  | None => {}
  | Some(num) =>
    let next = updateDive(state, event.targetId, dive => {...dive, number: num})
    let key = num == 1 ? "diveNumber.num1" : "diveNumber.stackNorthNum"
    let alerts = world.player.matches(event.targetId)
      ? [withValues(authoredAlert(key, ~options=Rules.info), numberValues(num))]
      : []
    {state: next, alerts}
  }
}
let diveDirectionCollect_updateState = ({state, event}: context) =>
  switch event.effectId {
  | "AC3" => updateDive(state, event.targetId, dive => {...dive, direction: Circle})
  | "AC4" =>
    updateDive(state, event.targetId, dive => {
      ...dive,
      direction: Up,
      arrowGroup: arrowGroup(event.durationMs),
    })
  | "AC5" =>
    updateDive(state, event.targetId, dive => {
      ...dive,
      direction: Down,
      arrowGroup: arrowGroup(event.durationMs),
    })
  | _ => state
  }
let diveDirection_postRun = ({state} as context: context): Rules.decision =>
  switch (mineNumber(context), mine(context)->Option.flatMap(dive => dive.direction)) {
  | (Some(num), Some(direction)) =>
    let key = switch direction {
    | Circle => hasArrows(state, num) ? "circleWithArrows" : "circleAllCircles"
    | Up => "upArrow"
    | Down => "downArrow"
    }
    Rules.alerts([
      withValues(
        authoredAlert("diveDir." ++ key, ~options={durationMs: 5000.0}),
        numberValues(num),
      ),
    ])
  | _ => {}
  }
let moveValue = inOut => dict{"inout": moveKey(inOut)}
let gnashAndLash_postRun = ({state, event, world} as context: context): Rules.decision => {
  let inOut = event.abilityId == "6712" ? Out : In
  // Each wheel cast starts an Eye cycle, even if the previous Eye hit is unobserved.
  let wave = max(state.pendingEye, state.eyeOfTyrant) + 1
  let key = gnashLashKey(state, mine(context), prior(state.previousDive, world), wave)
  let alerts = switch key {
  | None => inOutOnly(inOut, Alert, ~durationMs=5000.0, ())
  | Some(key) => [
      authoredAlert("gnashLash." ++ key, ~options={durationMs: 5000.0, values: moveValue(inOut)}),
    ]
  }
  {state: {...state, inOut, pendingEye: wave}, alerts}
}
let lashGnashFollowup_postRun = ({state, event, world} as context: context): Rules.decision => {
  let inOut = event.abilityId == "6715" ? In : Out
  let key = followupKey(state, mine(context), prior(state.previousDive, world))
  let alerts = switch key {
  | None => inOutOnly(inOut, Info, ())
  | Some(key) => [authoredAlert("gnashLashFollow." ++ key, ~options={values: moveValue(inOut)})]
  }
  {state: {...state, inOut}, alerts}
}
let divePositionCollect_updateState = ({state, event}: context) =>
  switch event.targetSnapshot.x {
  | Compass.Measured(x) => updateDive(state, event.targetId, dive => {...dive, x})
  | _ => state
  }
let afterEyeOfTyrant_postRun = ({state, world} as context: context): Rules.decision => {
  let wave = max(state.pendingEye, state.eyeOfTyrant + 1)
  let next = {...state, eyeOfTyrant: wave}
  switch mine(context) {
  | Some(own) if own.number->Option.isSome =>
    let key = soakTowerKey(state, own, wave, prior(state.previousDive, world))
    let alerts = switch key {
    | Some(key) => [
        authoredAlert(
          "postStack." ++ key,
          ~options={...Rules.info, values: moveValue(state.inOut)},
        ),
      ]
    | None if wave != 2 => inOutOnly(state.inOut, Info, ())
    | _ => []
    }
    {state: next, alerts}
  | _ => {state: next}
  }
}
@module("es-toolkit")
external omitDiveFields: (dive, array<string>) => dive = "omit"

let diveTowerWave_postRun = ({state, world} as context: context): Rules.decision => {
  let wave = state.diveWave + 1
  let spots = wave == 2 ? positions2 : positions1and3
  let dives = state.dives->Dict.toArray
  let positions =
    dives
    ->Array.filterMap(((id, dive)) => dive.x->Option.map(x => (id, x)))
    ->Array.toSorted(((_, left), (_, right)) => Float.compare(left, right))
  let previousDive = state.previousDive->Dict.copy
  if positions->Array.length == spots->Array.length {
    positions->Array.forEachWithIndex(((id, _), index) =>
      spots->Array.get(index)->Option.forEach(side => previousDive->Dict.set(id, side))
    )
  }
  let dives =
    dives->Array.map(((id, assignment)) => (id, omitDiveFields(assignment, ["x"])))->Dict.fromArray
  let next = {...state, diveWave: wave, dives, previousDive}
  if wave != 2 || mineNumber(context) != Some(1) {
    {state: next}
  } else {
    let alerts = switch prior(previousDive, world) {
    | Some(West) => [authoredAlert("postDive.northwestTower2")]
    | Some(East) => [authoredAlert("postDive.northeastTower2")]
    | Some(Middle) => []
    | None => [authoredAlert("postDive.unknownTower")]
    }
    {state: next, alerts}
  }
}
let singleDarkdragonTower_postRun = ({state} as context: context): Rules.decision => {
  let stackAfterGeirskogul = mineNumber(context)->Option.isSome && state.diveWave == 2
  let alerts = stackAfterGeirskogul ? [] : [authoredAlert("singleTower.text", ~options=Rules.info)]
  {state: {...state, waitingGeirskogul: true, stackAfterGeirskogul}, alerts}
}
let geirskogulMove_condition = ({state}: context) => state.waitingGeirskogul
let geirskogulMove_postRun = ({state}: context): Rules.decision => {
  let alert = state.stackAfterGeirskogul
    ? authoredAlert(
        "geirskogul.stackInOut",
        ~options={...Rules.info, values: moveValue(state.inOut)},
      )
    : authoredAlert("global.moveAway", ~options=Rules.info)
  {state: {...state, waitingGeirskogul: false, stackAfterGeirskogul: false}, alerts: [alert]}
}

let rules = [
  bindMarkerObserver({
    id: "dive-numbers",
    eventKind: HeadMarker,
    condition: onNidhogg,
    postRun: diveNumbers_postRun,
  }),
  bindEffect({
    id: "dive-direction-collect",
    eventKind: GainsEffect,
    match: {effectId: Many(["AC3", "AC4", "AC5"])},
    updateState: diveDirectionCollect_updateState,
  }),
  bindEffect({
    id: "dive-direction",
    eventKind: GainsEffect,
    match: {effectId: Many(["AC3", "AC4", "AC5"])},
    condition: isYou,
    delayMs: Fixed(500.0),
    guard: onNidhogg,
    postRun: diveDirection_postRun,
  }),
  bindAbility({
    id: "gnash-and-lash",
    eventKind: StartsUsing,
    match: {abilityId: Many(["6712", "6713"]), source: nidhogg},
    postRun: gnashAndLash_postRun,
  }),
  bindExecution({
    id: "lash-gnash-followup",
    eventKind: ActionExecution,
    match: {abilityId: Many(["6715", "6716"]), source: nidhogg},
    suppressMs: Fixed(6000.0),
    postRun: lashGnashFollowup_postRun,
  }),
  bindAbility({
    id: "dive-position-collect",
    eventKind: ActionEffect,
    match: darkJumps,
    updateState: divePositionCollect_updateState,
  }),
  bindExecution({
    id: "after-eye-of-tyrant",
    eventKind: ActionExecution,
    match: {abilityId: One("6714"), source: nidhogg},
    suppressMs: Fixed(1000.0),
    postRun: afterEyeOfTyrant_postRun,
  }),
  bindExecution({
    id: "dive-tower-wave",
    eventKind: ActionExecution,
    match: darkJumps,
    delayMs: Fixed(200.0),
    suppressMs: Fixed(1000.0),
    guard: onNidhogg,
    postRun: diveTowerWave_postRun,
  }),
  bindAbility({
    id: "single-darkdragon-tower",
    eventKind: ActionEffect,
    match: {abilityId: One("6711"), source: nidhogg},
    condition: isYou,
    suppressMs: Fixed(1000.0),
    postRun: singleDarkdragonTower_postRun,
  }),
  bindAbility({
    id: "geirskogul-move",
    eventKind: StartsUsing,
    match: {abilityId: One("670A"), source: nidhogg},
    condition: geirskogulMove_condition,
    suppressMs: Fixed(1000.0),
    postRun: geirskogulMove_postRun,
  }),
  onCast("drachenlance", {abilityId: One("670C"), source: nidhogg}, getBehind()),
]
