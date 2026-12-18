open EncounterDefinition
open! TopState

let settings: EncounterSettings.definition = {
  titleKey: "topTitle",
  groups: [{id: "omega", labelKey: "omegaVersion"}],
  options: [
    Select({
      id: "staffSwordDodge",
      groupId: "omega",
      labelKey: "staffSwordDodge",
      defaultValue: "far",
      choices: [{value: "far", labelKey: "dodgeFar"}, {value: "mid", labelKey: "dodgeMid"}],
    }),
  ],
}

let castPhases = matchAbility([("7B40", P2), ("8014", Sigma), ("8015", Omega)])
let effectPhases = matchAbility([
  ("7BFD", P1),
  ("7B13", P3),
  ("7B47", P4),
  ("7B7C", Delta),
  ("7F72", P6),
])

let moveToPhase = (state: state, phase) =>
  switch phase {
  | Some(phase) if phase != state.phase => {
      ...state,
      phase,
      dynamis: TopDynamis.enterDynamis(state, phase),
      helloWorld: {...state.helloWorld, monitors: []},
    }
  | _ => state
  }
let phaseCast_updateState = ({event, state}: context) =>
  moveToPhase(state, castPhases.get(event.abilityId))
let phaseEffect_updateState = ({event, state}: context) =>
  moveToPhase(state, effectPhases.get(event.abilityId))
let headmarkerOffset_condition = ({state}: context) =>
  state.markerOffset->Null.toOption->Option.isNone
let headmarkerOffset_updateState = ({event, state}: context) => {
  ...state,
  markerOffset: Null.make(Input.parseInt(event.markerId, 16) -. 23.0),
}

let rules =
  [
    bindAbility({
      id: "phase-cast",
      eventKind: StartsUsing,
      match: {abilityId: Many(castPhases.keys)},
      updateState: phaseCast_updateState,
    }),
    bindAbility({
      id: "phase-effect",
      eventKind: ActionEffect,
      match: {abilityId: Many(effectPhases.keys)},
      suppressMs: Fixed(20000.0),
      updateState: phaseEffect_updateState,
    }),
    bindMarkerObserver({
      id: "headmarker-offset",
      eventKind: HeadMarker,
      condition: headmarkerOffset_condition,
      updateState: headmarkerOffset_updateState,
    }),
  ]
  ->Array.concat(TopBeetle.rules)
  ->Array.concat(TopPartySynergy.rules)
  ->Array.concat(TopHelloWorld.rules)
  ->Array.concat(TopDynamis.rules)
  ->Array.concat(TopAlphaOmega.rules)

let encounter = define({
  id: "ew-ultimate-the-omega-protocol",
  zoneId: Zone("462"),
  settings,
  initialState,
  triggers: rules,
})
