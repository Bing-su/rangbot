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

let headmarkerOffset_condition = ({state}: context) =>
  state.markerOffset->Null.toOption->Option.isNone
let headmarkerOffset_updateState = ({event, state}: context) => {
  ...state,
  markerOffset: Null.make(Float.parseInt(event.markerId, ~radix=16) -. kyriosMarker),
}

let rules =
  TopPhases.rules
  ->Array.concat([
    bindMarkerObserver({
      id: "headmarker-offset",
      eventKind: HeadMarker,
      condition: headmarkerOffset_condition,
      updateState: headmarkerOffset_updateState,
    }),
  ])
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
