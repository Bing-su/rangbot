open EncounterDefinition

let encounter = define({
  id: "dt-trial-suzaku-un",
  zoneId: Zone("4F8"),
  triggers: [
    onCast("raidwide", {abilityId: Many(["A7FC", "A807"]), source: "Suzaku"}, aoe()),
    onHeadMarker("rekindle", One("008B"), spread(), ~condition=isTarget),
    onCast("cremate", {abilityId: One("A7FB"), source: "Suzaku"}, tankBuster()),
    onCast(
      "phantom-flurry-buster",
      {abilityId: One("A804"), source: "Suzaku"},
      callout("global.tankBuster"),
    ),
    onActionExecution(
      "phantom-flurry-behind",
      {abilityId: One("A804"), source: "Suzaku"},
      getBehind(),
    ),
    onHeadMarker("scathing-net", One("00A1"), stack()),
    onCast(
      "mesmerizing-melody",
      {abilityId: One("A802"), source: "Suzaku"},
      callout("global.getOut"),
    ),
    onCast("ruthless-refrain", {abilityId: One("A803"), source: "Suzaku"}, callout("global.getIn")),
  ],
})
