open EncounterDefinition

let cast = HuntCasts.from("Fan Ail")

let encounter = HuntCasts.encounter(
  ~id="ew-hunt-fan-ail",
  ~zones=Zone("3C0"),
  [
    cast("cyclone-wing", One("6AF4"), aoe()),
    cast("plummet", One("6AF2"), callout("global.awayFromFront")),
    cast("divebomb", One("6AED"), callout("global.awayFromFront")),
    cast("death-sentence", One("6AF3"), tankBuster(~options={severity: Info}, ())),
  ],
)
