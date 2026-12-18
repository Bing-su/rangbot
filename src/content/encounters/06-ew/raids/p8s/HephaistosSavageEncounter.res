open EncounterDefinition
type state = HephaistosSavageState.state
let initialState = HephaistosSavageState.initialState

// The first automatic attack cue silently starts a twenty-second suppression window.
let tankAutos = bindTimelineCue({
  id: "tank-autos",
  on: {
    kind: TimelineCue,
    eventId: Many(
      [
        50917,
        50948,
        51069,
        51740,
        51771,
        51801,
        52163,
        52193,
        52314,
        52344,
        53050,
        53080,
        53202,
      ]->Array.map(stamp => "final/main/auto-" ++ Int.toString(stamp)),
    ),
    beforeMs: 8000.0,
    suppressMs: 20000.0,
  },
  condition: ({state}) => state->Option.mapOr(false, (state: state) => state.final),
  alert: authoredAlert("tankAutos"),
})

let rules =
  [tankAutos]
  ->Array.concat(HephaistosSavageDoor.rules)
  ->Array.concat(HephaistosSavageFinal.rules)

let encounter = define({
  id: "ew-raid-p8s",
  zoneId: Zone("440"),
  initialState,
  triggers: rules,
})
