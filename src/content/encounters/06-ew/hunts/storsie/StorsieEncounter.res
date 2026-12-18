open EncounterDefinition

let source = "Storsie"
let cast = HuntCasts.from(source)

let encounter = casts(
  ~id="ew-hunt-storsie",
  ~zoneId="3BC",
  [
    cast("fangs-end", One("6AE1"), tankBuster(~options={severity: Info}, ())),
    HuntCasts.actionFrom(source, "earth-aspect", "6ADA", getBehind()),
    HuntCasts.actionFrom(source, "wind-aspect", "6ADB", callout("global.getIn")),
    HuntCasts.actionFrom(source, "lightning-aspect", "6ADC", callout("global.getOut")),
  ],
)
