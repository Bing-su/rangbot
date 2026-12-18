open EncounterDefinition

let boss = "Sugar Riot"

let encounter = define({
  id: "dt-raid-r6n",
  zoneId: Zone("4EA"),
  initialState: PairedTargetCleave.initialState,
  resetOn: PairedTargetCleave.resetOn,
  triggers: [
    onCast("mousse-mural", {abilityId: One("A66F"), source: boss}, aoe()),
    bindMarker({
      id: "pudding-party",
      eventKind: HeadMarker,
      match: {markerId: One("0131")},
      response: stack(),
    }),
    PairedTargetCleave.marker("color-riot", "0156"),
    bindAbility({
      id: "mousse-touch-up",
      eventKind: StartsUsing,
      match: {abilityId: One("A675"), source: boss},
      suppressMs: Fixed(5000.0),
      response: spread(),
    }),
    bindAbility({
      id: "taste-of-fire",
      eventKind: StartsUsing,
      match: {abilityId: Many(["A65B", "A65C"]), source: boss},
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("waterStacks", ~options={severity: Info}),
    }),
    bindAbility({
      id: "taste-of-thunder",
      eventKind: StartsUsing,
      match: {abilityId: One("A65E"), source: boss},
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("landSpread", ~options={severity: Info}),
    }),
  ],
})
