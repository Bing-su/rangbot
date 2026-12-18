open EncounterDefinition

let cast = castFrom("Starcrier")

let encounter = casts(
  ~id="dt-hunt-starcrier",
  ~zoneId="4A5",
  [
    cast("wingsbreadth", One("90AE"), callout("global.outOfMelee")),
    cast("stormwall", One("90AF"), callout("global.getIn")),
    cast("aero", One("912B"), callout("global.aoe", ~options={severity: Info})),
    cast("swiftwind", One("91B9"), callout("global.awayFromFront")),
  ],
)
