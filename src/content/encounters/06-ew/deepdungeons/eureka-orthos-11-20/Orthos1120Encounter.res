open EncounterDefinition

let encounter = casts(
  ~id="ew-deep-dungeon-eureka-orthos-11-20",
  ~zoneId="44C",
  [
    onCast(
      "mean-thrash",
      {abilityId: One("7E93"), source: "Orthos Sawtooth"},
      callout("global.goFront"),
    ),
  ],
)
