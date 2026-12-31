open EncounterDefinition

let source = "Narrow-rift"
let cast = HuntCasts.from(source)

let outThenIn = "6AC3"
let inThenOut = "6AC4"

let encounter = HuntCasts.encounter(
  ~id="ew-hunt-narrow-rift",
  ~zones=Zone("3C0"),
  ~rootActor=HuntCasts.identifyActionSource,
  ~resetOn=[combatReset(Entered)],
  [
    cast("empty-promise-donut", One("6B60"), callout("global.getIn")),
    cast("empty-promise-circle", One("6B5F"), callout("global.getOut")),
    cast(
      "refrain-out-first",
      One(outThenIn),
      callout("outThenIn", ~options={severity: Info, speechKey: "global.outThenInSpeech"}),
    ),
    cast(
      "refrain-in-first",
      One(inThenOut),
      callout("inThenOut", ~options={severity: Info, speechKey: "global.inThenOutSpeech"}),
    ),
    HuntCasts.actionFrom(source, "vanishing-ray", "6AC5", getBehind()),
    HuntCasts.actionFrom(
      source,
      "refrain-in-second",
      outThenIn,
      callout("global.getIn", ~options=info),
      ~suppressMs=1000.0,
    ),
    HuntCasts.actionFrom(
      source,
      "refrain-out-second",
      inThenOut,
      callout("global.getOut", ~options=info),
      ~suppressMs=1000.0,
    ),
  ],
)
