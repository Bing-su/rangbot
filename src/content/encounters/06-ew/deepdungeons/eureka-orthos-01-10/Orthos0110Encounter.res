open EncounterDefinition

let encounter = casts(
  ~id="ew-deep-dungeon-eureka-orthos-01-10",
  ~zoneId="44B",
  [
    onCast(
      "big-burst",
      {abilityId: One("7E7D"), source: "Orthos Grenade"},
      callout("global.getOut"),
    ),
    onCast(
      "wild-horn",
      {abilityId: One("7E7C"), source: "Orthos Behemoth"},
      knockback(),
      ~options={condition: isTarget},
    ),
    onCast(
      "dread-gaze",
      {abilityId: One("7E82"), source: "Orthos Fachan"},
      callout("global.awayFromFront"),
    ),
    onCast("mandrastorm", {abilityId: One("7AF7"), source: "Gancanagh"}, aoe()),
  ],
)
