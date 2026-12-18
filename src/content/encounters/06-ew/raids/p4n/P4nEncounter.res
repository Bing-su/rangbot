open EncounterDefinition

let source = "Hesperos"
let cast = castFrom(source)

let shifts =
  [
    ("north", "6A4A", "6DAE"),
    ("east", "6A4C", "6DB0"),
    ("south", "6A4B", "6DAF"),
    ("west", "6A4D", "6DB1"),
  ]->Array.flatMap(((side, cleave, knockback)) => [
    cast(side ++ "-shift-cleave", One(cleave), callout("shiftCleave." ++ side)),
    onCast(
      side ++ "-shift-knockback",
      {abilityId: One(knockback), source},
      callout("shiftKnockback." ++ side),
      ~delayMs=Fixed(2000.0),
    ),
  ])

let encounter = casts(
  ~id="ew-raid-p4n",
  ~zoneId="3F0",
  [
    cast("elegant-evisceration", One("6A50"), tankCleave(~options={severity: Alert}, ())),
    cast("levinstrike-pinax", One("6A3F"), callout("goToCorner")),
    onCast(
      "well-pinax",
      {abilityId: One("6A3E"), source},
      callout("middleKnockback"),
      ~delayMs=Fixed(4000.0),
    ),
    cast("acid-pinax", One("6A3C"), spread()),
    cast("lava-pinax", One("6A3D"), callout("global.stackMarker")),
    cast("raidwide", Many(["6A51", "6A40"]), aoe()),
    cast("hell-skewer", One("6A4F"), callout("global.awayFromFront")),
    onCast(
      "belone-coils",
      {abilityId: One("69DD"), source},
      callout("otherRoleTower", ~options={severity: Info}),
      ~delayMs=Fixed(2000.0),
    ),
    ...shifts,
    cast("belone-bursts", One("69D9"), callout("otherRoleOrbs", ~options={severity: Info})),
  ],
)
