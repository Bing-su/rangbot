open EncounterDefinition

let source = "Yilan"
let cast = HuntCasts.from(source)
let ids = ForcedMarch.effectIds

let encounter = HuntCasts.encounter(
  ~id="ew-hunt-yilan",
  ~zones=Zone("3BD"),
  ~rootActor=HuntCasts.identifyCastOrEffectSource,
  [
    EffectReminder.personal(
      "forward-march",
      {effectId: One(ids.forward), source},
      callout("forwardMarch"),
      ~at=BeforeExpiry(4000.0),
    ),
    EffectReminder.personal(
      "about-face",
      {effectId: One(ids.backward), source},
      callout("backwardMarch"),
      ~at=BeforeExpiry(4000.0),
    ),
    onGainsEffect(
      "left-face",
      {effectId: One(ids.left), source},
      callout("leftMarch"),
      ~condition=isEffectTarget,
    ),
    onGainsEffect(
      "right-face",
      {effectId: One(ids.right), source},
      callout("rightMarch"),
      ~condition=isEffectTarget,
    ),
    cast("brackish-rain", One("6A62"), getBehind()),
    cast("mini-light", One("6A5F"), callout("global.getOut")),
  ],
)
