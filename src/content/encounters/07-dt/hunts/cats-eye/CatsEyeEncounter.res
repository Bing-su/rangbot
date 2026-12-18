open EncounterDefinition

let cast = castFrom("Cat's Eye")

let encounter = casts(
  ~id="dt-hunt-cats-eye",
  ~zoneId="4A8",
  [
    cast("gravitational-wave", One("9BCF"), callout("global.aoe", ~options={severity: Info})),
    cast("jump-away", One("966E"), callout("faceAwayLanding", ~options={durationMs: 7500.0})),
    cast("jump-toward", One("966F"), callout("faceTowardLanding", ~options={durationMs: 7500.0})),
    cast("stack-away", One("9673"), callout("stackAway")),
    cast("stack-toward", One("9AF4"), callout("stackToward")),
  ],
)
