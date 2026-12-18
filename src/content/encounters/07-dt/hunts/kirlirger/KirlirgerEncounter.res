open EncounterDefinition

let cast = castFrom("Kirlirger the Abhorrent")

let encounter = casts(
  ~id="dt-hunt-kirlirger",
  ~zoneId="4A3",
  [
    cast("out", Many(["9A28", "9A23", "9A3C"]), callout("global.getOut")),
    cast("under", Many(["9A29", "9BC3", "9A27"]), callout("global.getUnder")),
    cast("behind", Many(["9A2A", "9A31", "9A72"]), getBehind()),
    cast("front", Many(["9A2B", "9BC5", "9A35"]), callout("global.goFront")),
    cast("enervating-gloom", One("9A38"), stack(~options={severity: Info}, ())),
    cast("flying-fist", One("9A64"), callout("global.awayFromFront")),
    cast("odious-uproar", One("9A39"), aoe()),
  ],
)
