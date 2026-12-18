open EncounterDefinition

let boss = "Sugar Riot"

let encounter = define({
  id: "dt-raid-r6n",
  zoneId: Zone("4EA"),
  initialState: PairedTargetCleave.initialState,
  resetOn: PairedTargetCleave.resetOn,
  triggers: [
    onCast("mousse-mural", {abilityId: One("A66F"), source: boss}, aoe()),
    onHeadMarker("pudding-party", One("0131"), stack()),
    PairedTargetCleave.marker("color-riot", "0156"),
    onCast("mousse-touch-up", {abilityId: One("A675"), source: boss}, spread(), ~suppressMs=5000.0),
    onCast(
      "taste-of-fire",
      {abilityId: Many(["A65B", "A65C"]), source: boss},
      callout("waterStacks", ~options={severity: Info}),
      ~suppressMs=5000.0,
    ),
    onCast(
      "taste-of-thunder",
      {abilityId: One("A65E"), source: boss},
      callout("landSpread", ~options={severity: Info}),
      ~suppressMs=5000.0,
    ),
  ],
})
