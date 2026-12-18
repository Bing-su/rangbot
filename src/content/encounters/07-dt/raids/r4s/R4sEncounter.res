open EncounterDefinition
module Fight = R4sState
let initialState = Fight.initialState
let settings = R4sSettings.settings
let inDoor = ({state}: Fight.context) => state.phase == "door"

let rules =
  R4sWallBoss.rules
  ->Array.concat(R4sSabbaths.rules)
  ->Array.concat(R4sSunrise.rules)
  ->Array.concat(R4sRainingSwords.rules)
  ->Array.concat(R4sWitchHunt.rules)
  ->Array.concat(R4sElectrope.rules)
  ->Array.concat(R4sElectronStream.rules)
  ->Array.concat(R4sFulminousField.rules)
  ->Array.concat([
    onCast("wrath-of-zeus", {abilityId: One("95EF"), source: "Wicked Thunder"}, bigAoe()),
    onHeadMarker("wicked-bolt", One("013C"), stack(), ~condition=inDoor),
    bindTimelineCue({
      id: "soulshock",
      eventId: One("fight/main/soulshock-3752"),
      beforeMs: 4000.0,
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
