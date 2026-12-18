open EncounterDefinition

let cast = (id, abilityId, response) =>
  onCast(id, {abilityId: One(abilityId), source: "Zodiark"}, response)

let encounter = casts(
  ~id="ew-trial-zodiark",
  ~zoneId="3E0",
  [
    cast("ania", "6B62", tankBuster({})),
    cast("algedon-ne", "67D1", callout("algedonNe")),
    cast("algedon-nw", "67D2", callout("algedonNw")),
  ],
)
