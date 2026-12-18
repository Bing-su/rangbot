open EncounterDefinition

let source = "Narrow-rift"
let cast = HuntCasts.from(source)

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
      One("6AC3"),
      callout("outThenIn", ~options={severity: Info, speechKey: "global.outThenInSpeech"}),
    ),
    cast(
      "refrain-in-first",
      One("6AC4"),
      callout("inThenOut", ~options={severity: Info, speechKey: "global.inThenOutSpeech"}),
    ),
    HuntCasts.actionFrom(source, "vanishing-ray", "6AC5", getBehind()),
    HuntCasts.actionFrom(
      source,
      "refrain-in-second",
      "6AC3",
      callout("global.getIn", ~options={severity: Info}),
      ~suppressMs=1000.0,
    ),
    HuntCasts.actionFrom(
      source,
      "refrain-out-second",
      "6AC4",
      callout("global.getOut", ~options={severity: Info}),
      ~suppressMs=1000.0,
    ),
  ],
)
