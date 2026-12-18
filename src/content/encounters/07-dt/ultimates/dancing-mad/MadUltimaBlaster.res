open EncounterDefinition
open! MadState
module Rules = MadRules
open MadPhase

let markers = ["0150", "0151", "0152", "0153", "01B5", "01B6", "01B7", "01B8"]
let umbraSmashJumpAnchor_condition = ({state} as context: context) =>
  inP3(context) && !state.blaster.jumpSeen
let umbraSmashJumpAnchor_updateState = ({state}: context) => {
  ...state,
  blaster: {...state.blaster, jumpSeen: true},
}
let ultimaBlasterRotation_condition = ({state} as context: context) =>
  inP3(context) &&
  state.blaster.jumpSeen &&
  state.blaster.first->Null.toOption != Some("unresolved") &&
  state.blaster.rotation->Null.toOption->Option.isNone
let ultimaBlasterRotation_postRun = ({state, event}: context): option<Rules.decision> =>
  switch event.heading {
  | Compass.Measured(heading) =>
    let dir = Input.direction8(Compass.headingBearingRadians(heading))
    // The pulse carries no ordinal. After the opener, two adjacent headings establish the route.
    switch state.blaster.first->Null.toOption {
    | None => Some({state: {...state, blaster: {...state.blaster, first: Null.make(dir)}}})
    | Some(first) if first == "unresolved" || first == dir => None
    | Some(first) =>
      let step = mod(directions8->Array.indexOf(dir) - directions8->Array.indexOf(first) + 8, 8)
      if step != 1 && step != 7 {
        Some({state: {...state, blaster: {...state.blaster, first: Null.make("unresolved")}}})
      } else {
        // Player movement rotates opposite the blaster headings.
        let rotation = step == 7 ? Clockwise : Counterclockwise
        let alert = authoredAlert(
          "ultimaBlaster." ++ spinKey(rotation),
          ~options={
            ...Rules.info,
            durationMs: 10000.0,
            values: dict{"first": first},
          },
        )
        Some({
          state: {...state, blaster: {...state.blaster, rotation: Null.make(rotation)}},
          alerts: [alert],
        })
      }
    }
  | _ => None
  }
let ultimaBlasterNumber_condition = context => inP3(context) && isYou(context)
let ultimaBlasterNumber_postRun = ({state, event}: context) => {
  let index = markers->Array.indexOf(event.markerId)
  if index < 0 {
    None
  } else {
    let number = Rules.numeric(index + 1)
    let options = {...Rules.info, durationMs: 12000.0}
    let alert = switch (state.blaster.first->Null.toOption, state.blaster.rotation->Null.toOption) {
    | (Some(first), Some(rotation)) if first != "unresolved" =>
      let turn = Int.toFloat(index * 2 + 1)
      let dir = rotate16(first, rotation == Clockwise ? turn : -.turn)
      withValues(
        authoredAlert("ultimaBlasterNumberDirection", ~options),
        dict{"number": number, "dir": Text(dir)},
      )
    | _ => withValues(authoredAlert("ultimaBlasterNumber", ~options), dict{"number": number})
    }
    Some(Rules.alerts([alert]))
  }
}
let slapHappy_postRun = ({event}: context) =>
  Rules.alert(event.abilityId == "BAE6" ? "slapHappyRight" : "slapHappyLeft")

let rules = [
  bindAbility({
    id: "umbra-smash-early",
    eventKind: ActionEffect,
    match: {source: chaos, abilityId: Many(["BAFD", "BAFE"])},
    condition: inP3,
    delayMs: Fixed(10000.0),
    suppressMs: Fixed(100000.0),
    task: {cancelOn: endKefkaPhase},
    alert: authoredAlert("umbraBaitJump", ~options={severity: Info}),
  }),
  bindAbility({
    id: "umbra-smash-jump-anchor",
    eventKind: StartsUsing,
    match: {source: chaos, abilityId: One("BB00")},
    condition: umbraSmashJumpAnchor_condition,
    updateState: umbraSmashJumpAnchor_updateState,
  }),
  Rules.castExtraDecision({
    id: "ultima-blaster-rotation",
    eventKind: AbilityExtra,
    match: {id: One("BAE3")},
    condition: ultimaBlasterRotation_condition,
    suppressMs: Fixed(1000.0),
    postRun: ultimaBlasterRotation_postRun,
  }),
  bindMarkerDecision({
    id: "ultima-blaster-number",
    eventKind: HeadMarker,
    match: {markerId: Many(["0150", "0151", "0152", "0153", "01B5", "01B6", "01B7", "01B8"])},
    condition: ultimaBlasterNumber_condition,
    postRun: ultimaBlasterNumber_postRun,
  }),
  bindAbility({
    id: "slap-happy",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: Many(["BAE6", "BAE7"])},
    postRun: slapHappy_postRun,
  }),
  bindAbility({
    id: "damning-edict",
    eventKind: StartsUsing,
    match: {source: chaos, abilityId: One("BB01")},
    alert: authoredAlert("damningEdictBehindChaos", ~options={severity: Info}),
  }),
]
