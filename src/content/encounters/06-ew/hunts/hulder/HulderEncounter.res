open EncounterDefinition

let cast = HuntCasts.from("Hulder")

let encounter = casts(
  ~id="ew-hunt-hulder",
  ~zoneId="3BC",
  [
    cast(
      "lay-of-mislaid-memory",
      One("69C1"),
      callout("global.awayFromFront", ~options={severity: Info}),
    ),
    cast("tempestuous-wrath", One("69C3"), callout("followCharge", ~options={severity: Info})),
    cast("rotting-elegy", One("69C4"), callout("global.getUnder")),
    cast("storm-of-color", One("69C6"), tankBuster(~options={severity: Info}, ())),
    cast("ode-to-lost-love", One("69C5"), aoe()),
  ],
)
