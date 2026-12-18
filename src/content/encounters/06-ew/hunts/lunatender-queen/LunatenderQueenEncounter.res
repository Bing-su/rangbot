open EncounterDefinition

let cast = HuntCasts.from("Lunatender Queen")

let encounter = casts(
  ~id="ew-hunt-lunatender-queen",
  ~zoneId="3BF",
  [
    cast("out", Many(["6AE5", "6AEA"]), callout("global.getOut")),
    cast("under", Many(["6AE4", "6AEB"]), callout("global.getUnder", ~options={severity: Info})),
    cast("avert-your-eyes", One("6AE3"), callout("global.lookAway", ~options={severity: Info})),
    cast("avert-your-eyes-whim", One("6AE9"), callout("lookTowards", ~options={severity: Info})),
    cast("999000-needles", One("6AE6"), callout("global.outOfMelee", ~options={severity: Info})),
  ],
)
