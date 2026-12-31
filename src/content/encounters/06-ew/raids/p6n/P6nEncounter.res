open EncounterDefinition

type rotation = {markerId: string}
type rotationContext = {event: rotation}
let source = "Hegemone"
let cast = castFrom(source)

let rotation = matchMarkers([("00A7", "rotateLeft"), ("00A8", "rotateRight")])
let glossomorph: effectMatch = {effectId: One("CF2")}

let encounter = define({
  id: "ew-raid-p6n",
  zoneId: Zone("43B"),
  initialState: TankCleaveMarkers.initialState,
  triggers: [
    cast("hemitheos-dark", One("784E"), aoe()),
    cast("choros-ixou-sides", One("7858"), callout("goFrontBack")),
    cast("choros-ixou-front-back", One("7857"), callout("global.sides")),
    ...TankCleaveMarkers.rules("synergy", "0157"),
    bindEffect({
      id: "glossomorph-duration",
      eventKind: GainsEffect,
      match: glossomorph,
      condition: isEffectTarget,
      postRun: ({event}: targetedEffectContext) => {
        let key = event.durationMs > 15000.0 ? "longParasite" : "shortParasite"
        {alerts: [authoredAlert(key, ~options=info)]}
      },
    }),
    EffectReminder.personal(
      "glossomorph-direction",
      glossomorph,
      callout("faceOutside"),
      ~at=BeforeExpiry(6000.0),
    ),
    bindMarker({
      id: "strophe-ixou",
      eventKind: HeadMarker,
      match: {markerId: Many(rotation.keys)},
      postRun: ({event}: rotationContext) => {
        let key = rotation.require(event.markerId)
        {alerts: [authoredAlert(key, ~options=info)]}
      },
    }),
    onHeadMarker("dark-ashes", One("0065"), spread(), ~condition=isTarget),
    onActionExecution(
      "aetherial-exchange",
      {abilityId: One("784D"), source},
      callout("oppositeTetheredSafespot"),
    ),
  ],
})
