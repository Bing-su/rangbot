open EncounterDefinition

let rules =
  AthenaSavageCommon.lifecycle
  ->Array.concat(AthenaSavageCommon.rules)
  ->Array.concat(AthenaSavageTankCleaves.rules)
  ->Array.concat(AthenaSavageEngravement.rules)
  ->Array.concat(AthenaSavageSuperchain.rules)
  ->Array.concat(AthenaSavageWings.rules)
  ->Array.concat(AthenaSavagePalladion.rules)
  ->Array.concat(AthenaSavageGaiaochos.rules)
  ->Array.concat(AthenaSavageCaloric.rules)
  ->Array.concat(AthenaSavageClassical.rules)
  ->Array.concat(AthenaSavagePangenesis.rules)

let encounter = define({
  id: "ew-raid-p12s",
  zoneId: Zone("482"),
  settings: AthenaSavageSettings.settings,
  initialState: AthenaSavageState.initialState,
  triggers: rules,
})
