open EncounterDefinition

let cast = HuntCasts.from("Ophioneus")

let encounter = casts(
  ~id="ew-hunt-ophioneus",
  ~zoneId="3C1",
  [
    cast("scratch", One("6AD4"), tankBuster(~options={severity: Info}, ())),
    cast("right-maw", One("6AD6"), goLeft()),
    cast("left-maw", One("6AD7"), goRight()),
    cast("pyric-circle", One("6AD8"), callout("global.getUnder", ~options={severity: Info})),
    cast("pyric-burst", One("6AD9"), callout("global.getOut")),
    cast(
      "leaping-pyric-circle",
      One("6ACD"),
      callout("followJump", ~options={speechKey: "followJumpSpeech"}),
    ),
    cast("leaping-pyric-burst", One("6ACE"), callout("awayFromJump")),
  ],
)
