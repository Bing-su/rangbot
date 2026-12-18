open EncounterDefinition

let encounter = define({
  id: "dt-alliance-jeuno-first-walk",
  zoneId: Zone("4E0"),
  initialState: JeunoState.initialState,
  triggers: JeunoPrishe.rules
  ->Array.concat(JeunoFafnir.rules)
  ->Array.concat(JeunoAngels.rules)
  ->Array.concat(JeunoShadowLord.rules),
})
