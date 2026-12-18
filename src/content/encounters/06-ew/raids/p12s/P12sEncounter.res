open EncounterDefinition

let rules =
  P12sCommon.lifecycle
  ->Array.concat(P12sCommon.rules)
  ->Array.concat(P12sTankCleaves.rules)
  ->Array.concat(P12sEngravement.rules)
  ->Array.concat(P12sSuperchain.rules)
  ->Array.concat(P12sWings.rules)
  ->Array.concat(P12sPalladion.rules)
  ->Array.concat(P12sGaiaochos.rules)
  ->Array.concat(P12sCaloric.rules)
  ->Array.concat(P12sClassical.rules)
  ->Array.concat(P12sPangenesis.rules)

let encounter = define({
  id: "ew-raid-p12s",
  zoneId: Zone("482"),
  settings: P12sSettings.settings,
  initialState: P12sState.initialState,
  triggers: rules,
})
