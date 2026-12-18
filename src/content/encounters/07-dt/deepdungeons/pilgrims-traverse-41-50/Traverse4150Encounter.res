open EncounterDefinition

let source = "Ogbunabali"
let cast = castFrom(source)
let weapon = castFrom("Traverse Weapon")
let petreffigy = "Traverse Petreffigy"
let info = {severity: Info}

let beforeImpact = (id, abilityId, source, output) =>
  onCast(id, {abilityId: One(abilityId), source}, output, ~delayMs=beforeCastEnds(3000.0))

let encounter = casts(
  ~id="dt-deep-dungeon-pilgrims-traverse-41-50",
  ~zoneId="505",
  [
    weapon("smite-of-rage", One("AEAA"), callout("global.awayFromFront")),
    weapon("whirl-of-rage", One("AEAB"), callout("global.outOfMelee", ~options=info)),
    beforeImpact(
      "tortoise-stomp",
      "A2FC",
      "Traverse Tolba",
      callout("global.outOfMelee", ~options=info),
    ),
    onCast(
      "creeping-combination",
      {abilityId: One("A37E"), source: "Traverse Triffid"},
      callout("global.sides"),
    ),
    castFrom(petreffigy)("magnetic-shock", One("A1D3"), callout("drawIn", ~options=info)),
    beforeImpact("plaincracker", "A228", petreffigy, callout("global.getOut")),
    onCast(
      "dripping-fang",
      {abilityId: One("A37A"), source: "Traverse Anaconda"},
      stunOrInterrupt(),
    ),
    onCast(
      "tail-smash",
      {abilityId: One("AEA7"), source: "Traverse Pincerbeak"},
      callout("global.getOut"),
    ),
    cast("liquefaction", One("AA0B"), callout("standOnRock")),
    onHeadMarker("sandpit", One("0280"), callout("chasingSandpit"), ~condition=isTarget),
    beforeImpact(
      "biting-wind",
      "AA12",
      source,
      callout("standInQuicksand", ~options={countdownMs: 3000.0}),
    ),
  ],
)
