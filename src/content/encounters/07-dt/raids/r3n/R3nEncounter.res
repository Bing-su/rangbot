open EncounterDefinition

let encounter = define({
  id: "dt-raid-r3n",
  zoneId: Zone("4CD"),
  triggers: [
    onCast("brutal-burn", {abilityId: One("9429"), source: "Brute Bomber"}, stack()),
    onCast("brutal-impact", {abilityId: One("93D6"), source: "Brute Bomber"}, aoe()),
    onCast("knuckle-sandwich", {abilityId: One("93D5"), source: "Brute Bomber"}, tankBuster({})),
    onCast("lariat-east", {abilityId: One("9AD4"), source: "Brute Bomber"}, callout("east")),
    onCast("lariat-west", {abilityId: One("9AD5"), source: "Brute Bomber"}, callout("west")),
    onCast("murderous-mist", {abilityId: One("93B5"), source: "Brute Bomber"}, getBehind()),
    onCast(
      "barbarous-barrage",
      {abilityId: One("93B2"), source: "Brute Bomber"},
      callout("towers", ~options={severity: Info}),
    ),
    onCast(
      "clockwise",
      {abilityId: Many(["93D0", "9B42"]), source: "Brute Bomber"},
      callout("clockwise", ~options={severity: Info}),
    ),
    onCast(
      "counterclockwise",
      {abilityId: Many(["93D1", "9B43"]), source: "Brute Bomber"},
      callout("counterclockwise", ~options={severity: Info}),
    ),
    onCast(
      "fuses",
      {abilityId: One("93B6"), source: "Brute Bomber"},
      callout("fuses", ~options={severity: Info}),
    ),
    onCast(
      "lariat-east-west",
      {abilityId: One("9ADC"), source: "Brute Bomber"},
      callout("eastWest", ~options={severity: Info, durationMs: 15000.0}),
    ),
    onCast(
      "lariat-east-east",
      {abilityId: One("9ADD"), source: "Brute Bomber"},
      callout("eastEast", ~options={severity: Info, durationMs: 15000.0}),
    ),
    onCast(
      "lariat-west-east",
      {abilityId: One("9ADE"), source: "Brute Bomber"},
      callout("westEast", ~options={severity: Info, durationMs: 15000.0}),
    ),
    onCast(
      "lariat-west-west",
      {abilityId: One("9ADF"), source: "Brute Bomber"},
      callout("westWest", ~options={severity: Info, durationMs: 15000.0}),
    ),
  ],
})
