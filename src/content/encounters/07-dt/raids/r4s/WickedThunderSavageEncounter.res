open EncounterDefinition
module Fight = WickedThunderSavageState
let initialState = Fight.initialState
let settings = WickedThunderSavageSettings.settings
let inDoor = ({state}: Fight.context) => state.phase == "door"

let rules =
  WickedThunderSavageWallBoss.rules
  ->Array.concat(WickedThunderSavageSabbaths.rules)
  ->Array.concat(WickedThunderSavageSunrise.rules)
  ->Array.concat(WickedThunderSavageRainingSwords.rules)
  ->Array.concat(WickedThunderSavageWitchHunt.rules)
  ->Array.concat(WickedThunderSavageElectrope.rules)
  ->Array.concat(WickedThunderSavageElectronStream.rules)
  ->Array.concat(WickedThunderSavageFulminousField.rules)
  ->Array.concat([
    onCast("wrath-of-zeus", {abilityId: One("95EF"), source: "Wicked Thunder"}, bigAoe()),
    bindMarker({
      id: "wicked-bolt",
      eventKind: HeadMarker,
      match: {markerId: One("013C")},
      condition: inDoor,
      response: stack(),
    }),
    bindTimelineCue({
      id: "soulshock",
      on: {kind: TimelineCue, eventId: One("fight/main/soulshock-3752"), beforeMs: 4000.0},
      alert: authoredAlert("global.bigAoe", ~options={severity: Info, durationMs: 13000.0}),
    }),
  ])

let encounter = define({
  id: "dt-raid-r4s",
  zoneId: Zone("4D0"),
  settings,
  initialState,
  triggers: rules,
})
