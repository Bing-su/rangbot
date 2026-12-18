open EncounterDefinition

let catoblepas = "Treno Catoblepas"
let catoblepasCast = castFrom(catoblepas)
let amdusiasCast = castFrom("Amdusias")
let griffinCast = castFrom("Thundergust Griffin")

let encounter = casts(
  ~id="dt-dungeon-mistwake",
  ~zoneId="522",
  [
    catoblepasCast("earthquake", One("A93F"), aoe()),
    catoblepasCast(
      "thunder-ii",
      One("A943"),
      callout("spreadAwayFromRocks", ~options={severity: Info}),
    ),
    catoblepasCast("bedeviling-light", One("A942"), callout("hideBehindRock")),
    catoblepasCast("catoblepas-buster", One("A941"), tankBuster({})),
    onCast(
      "ray-on-you",
      {abilityId: One("AF19"), source: catoblepas},
      callout("pointLaserAwayFromRocks"),
      ~options={condition: isTarget},
    ),
    onCast(
      "ray-stack",
      {abilityId: One("AF19"), source: catoblepas},
      stack(),
      ~options={condition: context => !isTarget(context)},
    ),
    catoblepasCast("petribreath", One("A947"), callout("awayFromFront")),
    amdusiasCast("concerto-behind", One("B118"), getBehind()),
    amdusiasCast("concerto-front", One("B11D"), callout("goFront")),
    amdusiasCast("amdusias-raidwide", Many(["B126", "B120"]), aoe()),
    amdusiasCast("shockbolt", One("B12C"), tankBuster({})),
    amdusiasCast("amdusias-thunder-iii", One("B129"), stack()),
    griffinCast("thunderspark", One("B0EB"), aoe()),
    griffinCast("high-volts", One("B0EC"), spread()),
    griffinCast("golden-talons", One("B0F9"), tankBuster({})),
  ],
)
