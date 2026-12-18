open EncounterDefinition

let cast = HuntCasts.from("Aegeiros")

let encounter = casts(
  ~id="ew-hunt-aegeiros",
  ~zoneId="3BE",
  [
    cast("leafstorm", One("6C3C"), callout("outAndBehind", ~options={severity: Alarm})),
    cast("backhand-blow", One("6C40"), callout("getFront")),
  ],
)
