open EncounterDefinition

let dreamer = "Evil Dreamer"
let beatrice = "Beatrice"
let beatriceCast = castFrom(beatrice)
let scarmiglione = "Scarmiglione"
let scarmiglioneCast = castFrom(scarmiglione)

let encounter = define({
  id: "ew-dungeon-the-fell-court-of-troia",
  zoneId: Zone("42E"),
  triggers: [
    onCast(
      "dark-vision",
      {abilityId: Many(["73B8", "73BB"]), source: dreamer},
      callout("avoidEyeLasers", ~options={severity: Info}),
      ~suppressMs=5000.0,
    ),
    onCast(
      "dreamer-void-gravity",
      {abilityId: One("73BA"), source: dreamer},
      spread(),
      ~condition=isTarget,
    ),
    onCast(
      "unite-mare",
      {abilityId: One("73BC"), source: dreamer},
      callout("killOneEye", ~options={severity: Info}),
      ~suppressMs=5000.0,
    ),
    beatriceCast("death-foreseen", One("747D"), lookAwayFromSource()),
    onCast(
      "death-foreseen-rings",
      {abilityId: One("7484"), source: beatrice},
      callout("lookAwayFromRings"),
      ~suppressMs=10000.0,
    ),
    beatriceCast(
      "beatific-scorn",
      One("7475"),
      callout("avoidExplodingLines", ~options={severity: Info}),
    ),
    beatriceCast("hush", One("7480"), tankBuster()),
    onCast("void-nail", {abilityId: One("747F"), source: beatrice}, spread(), ~condition=isTarget),
    beatriceCast("eye-of-troia", One("747A"), aoe()),
    beatriceCast("antipressure", One("79E8"), stack()),
    scarmiglioneCast(
      "cursed-echo",
      One("7631"),
      callout("global.bleedAoe", ~options={severity: Info}),
    ),
    onCast(
      "rotten-rampage",
      {abilityId: One("7619"), source: scarmiglione},
      spread(),
      ~condition=isTarget,
    ),
    scarmiglioneCast("vacuum-wave", One("761C"), callout("knockbackIntoWall")),
    scarmiglioneCast("blighted-bladework", One("7633"), callout("global.getBehindAndOut")),
    scarmiglioneCast("blighted-sweep", One("7635"), getBehind()),
    scarmiglioneCast("void-vortex", Many(["7623", "762E"]), stack()),
    onCast(
      "scarmiglione-void-gravity",
      {abilityId: One("7622"), source: scarmiglione},
      spread(),
      ~condition=isTarget,
    ),
    scarmiglioneCast("firedamp", One("7637"), tankCleave()),
  ],
})
