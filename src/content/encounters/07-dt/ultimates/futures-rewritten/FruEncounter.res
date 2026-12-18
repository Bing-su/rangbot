open EncounterDefinition
open FruState
let settings = FruSettings.settings

let rules =
  FruFatebreaker.rules
  ->Array.concat(FruFrost.rules)
  ->Array.concat(FruOracle.rules)
  ->Array.concat(FruDuo.rules)

let encounter = define({
  id: "dt-ultimate-futures-rewritten",
  zoneId: Zone("4D6"),
  settings,
  initialState,
  triggers: rules,
})
