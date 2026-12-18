open EncounterDefinition

let cast = HuntCasts.from("Ker")

let encounter = HuntCasts.encounter(
  ~id="ew-hunt-ker",
  ~zones=Zones(["3BC", "3BD", "3BE", "3BF", "3C0", "3C1"]),
  [
    cast("heliovoid", One("6BF4"), callout("global.outOfMelee", ~options={severity: Info})),
    cast(
      "ancient-blizzard-iii",
      One("6BF5"),
      callout("global.getUnder", ~options={severity: Info}),
    ),
    cast("eternal-damnation", One("6BFF"), callout("global.lookAway", ~options={severity: Info})),
    cast("ancient-holy", One("6BFE"), callout("global.getOut")),
    cast("fore-interment", One("6BF9"), getBehind()),
    cast("rear-interment", One("6BFA"), callout("global.goFront")),
    cast("right-interment", One("6BFB"), goLeft()),
    cast("left-interment", One("6BFC"), goRight()),
  ],
)
