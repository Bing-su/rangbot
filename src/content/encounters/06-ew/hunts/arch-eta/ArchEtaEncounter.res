open EncounterDefinition

let source = "Arch-Eta"
let cast = HuntCasts.from(source)

let encounter = HuntCasts.encounter(
  ~id="ew-hunt-arch-eta",
  ~zones=Zone("3C0"),
  ~rootActor=HuntCasts.identifyActionSource,
  [
    cast("energy-wave", One("6A85"), callout("global.awayFromFront")),
    cast("sonic-howl", One("6A88"), aoe()),
    cast("tail-swipe", One("6A86"), callout("getFront")),
    cast("steel-fang", One("6A89"), tankBuster(~options={severity: Info}, ())),
    HuntCasts.actionFrom(
      source,
      "fanged-lunge",
      "6A8A",
      callout("awayFromJump", ~options={severity: Alarm}),
    ),
  ],
)
