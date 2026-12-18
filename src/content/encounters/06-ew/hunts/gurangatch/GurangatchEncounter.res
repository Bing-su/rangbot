open EncounterDefinition

let cast = HuntCasts.from("Gurangatch")

let encounter = casts(
  ~id="ew-hunt-gurangatch",
  ~zoneId="3C1",
  [
    cast(
      "left-hammer-slammer",
      One("6B65"),
      rightThenLeft({
        severity: Alarm,
        speechKey: "global.rightThenLeftSpeech",
      }),
    ),
    cast(
      "right-hammer-slammer",
      One("6B66"),
      leftThenRight({
        severity: Alarm,
        speechKey: "global.leftThenRightSpeech",
      }),
    ),
    cast("bone-shaker", One("6B78"), aoe()),
  ],
)
