open EncounterDefinition

let dancingGreen = castFrom("Dancing Green")

let encounter = define({
  id: "dt-raid-r5n",
  zoneId: Zone("4E8"),
  initialState: PairedTargetCleave.initialState,
  resetOn: PairedTargetCleave.resetOn,
  triggers: [
    dancingGreen("hustle-west", One("A6C9"), callout("west", ~options={severity: Info})),
    dancingGreen("hustle-east", One("A6CA"), callout("east", ~options={severity: Info})),
    PairedTargetCleave.marker("deep-cut", "01D7"),
    dancingGreen("full-beat", One("A6FF"), stack()),
    dancingGreen("raidwide", Many(["A6F9", "A6C8"]), aoe()),
    bindAbility({
      id: "eighth-beats",
      eventKind: StartsUsing,
      match: {abilityId: Many(["A702", "A703"]), source: "Dancing Green"},
      suppressMs: Fixed(5000.0),
      response: spread(),
    }),
  ],
})
