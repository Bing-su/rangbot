open EncounterDefinition

let source = "Erichthonios"
let cast = castFrom(source)

let encounter = casts(
  ~id="ew-raid-p1n",
  ~zoneId="3EA",
  [
    cast("flail-right", One("6DA2"), goLeft()),
    cast("flail-left", One("6DA3"), goRight()),
    cast("raidwide", Many(["65F4", "65E9", "65EA"]), aoe()),
    onHeadMarker("pitiless-flail-knockback", One("0001"), knockback(), ~condition=isTarget),
    onHeadMarker("pitiless-flail-stack", One("003E"), callout("global.stackMarker")),
    ErichthoniosEffects.intemperance(
      "intemperance",
      ~red="intemperanceRed",
      ~blue="intemperanceBlue",
    ),
    onCast(
      "heavy-hand",
      {abilityId: One("65F3"), source},
      tankBuster(),
      ~condition=CombatContext.shouldWarnForPhysicalTankBuster,
    ),
    ErichthoniosEffects.aetherchain("aetherchain"),
  ],
)
