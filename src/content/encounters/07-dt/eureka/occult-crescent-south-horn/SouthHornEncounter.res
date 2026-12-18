open EncounterDefinition
open! SouthHornState

let criticalEncounter_updateState = ({state}: context) => {...state, sisyphusWedge: Unknown}
let arenaUnsealed_updateState = ({state}: context) => {
  ...state,
  sisyphusWedge: Unknown,
  lancelight: initialLancelight(),
}
let squareCue = (id, eventId, messageKey) =>
  bindTimelineCue({
    id,
    eventId: One(eventId),
    beforeMs: 7000.0,
    alert: explicitAlert({messageKey: messageKey}),
  })

let rules =
  [
    bindActorControl({
      id: "critical-encounter",
      eventKind: ActorControl,
      match: {command: One("80000014")},
      updateState: criticalEncounter_updateState,
    }),
    bindSystemLog({
      id: "arena-unsealed",
      eventKind: SystemLogMessage,
      match: {id: One("7DE")},
      updateState: arenaUnsealed_updateState,
    }),
  ]
  ->Array.concat(SouthFieldCasts.rules)
  ->Array.concat(SouthFieldMechanics.rules)
  ->Array.concat(SouthTablet.rules)
  ->Array.concat(SouthDeadStars.rules)
  ->Array.concat(SouthMarble.rules)
  ->Array.concat(SouthBridge.rules)
  ->Array.concat(SouthGuardians.rules)
  ->Array.concat(SouthRuneAxe.rules)
  ->Array.concat(SouthMagitaur.rules)
  ->Array.concat([
    squareCue("rune-axe-square", "magitaur/staff-end/rune-axe-606050", "runeAxeSquare"),
    squareCue("holy-lance-square", "magitaur/staff-end/holy-lance-607318", "holyLanceSquare"),
  ])

let encounter = define({
  id: "dt-eureka-occult-crescent-south-horn",
  zoneId: Zone("4E4"),
  settings: SouthHornSettings.settings,
  initialState,
  triggers: rules,
})
