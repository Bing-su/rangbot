open EncounterDefinition

let source = "Yilan"
let cast = HuntCasts.from(source)
let ids = HuntForcedMarch.effectIds

let march = (id, effectId, message, ~leadMs=?) => {
  let delayMs = switch leadMs {
  | Some(leadMs) => Computed(HuntForcedMarch.beforeExpiry(leadMs))
  | None => Fixed(0.0)
  }
  onGainsEffect(
    id,
    {effectId: One(effectId), source},
    ~condition=HuntForcedMarch.isYou,
    ~delayMs,
    authoredAlert(message),
  )
}

let encounter = HuntCasts.encounter(
  ~id="ew-hunt-yilan",
  ~zones=Zone("3BD"),
  ~rootActor=HuntCasts.identifyCastOrEffectSource,
  [
    march("forward-march", ids.forward, "forwardMarch", ~leadMs=4000.0),
    march("about-face", ids.backward, "backwardMarch", ~leadMs=4000.0),
    march("left-face", ids.left, "leftMarch"),
    march("right-face", ids.right, "rightMarch"),
    cast("brackish-rain", One("6A62"), getBehind()),
    cast("mini-light", One("6A5F"), callout("global.getOut")),
  ],
)
