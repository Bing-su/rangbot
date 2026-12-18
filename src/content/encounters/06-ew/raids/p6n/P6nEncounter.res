open EncounterDefinition

type rotation = {markerId: string}
type rotationContext = {event: rotation}
let source = "Hegemone"
let cast = castFrom(source)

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
      match: {effectId: One("CF2")},
      condition: isEffectTarget,
      postRun: ({event}: targetedEffectContext) => {
        let key = event.durationMs > 15000.0 ? "longParasite" : "shortParasite"
        {alerts: [authoredAlert(key, ~options={severity: Info})]}
      },
    }),
    bindEffect({
      id: "glossomorph-direction",
      eventKind: GainsEffect,
      match: {effectId: One("CF2")},
      condition: isEffectTarget,
      delayMs: Computed(effectLeadTime(6000.0, _)),
      alert: authoredAlert("faceOutside"),
    }),
    bindMarker({
      id: "strophe-ixou",
      eventKind: HeadMarker,
      match: {markerId: Many(["00A7", "00A8"])},
      postRun: ({event}: rotationContext) => {
        let key = event.markerId == "00A7" ? "rotateLeft" : "rotateRight"
        {alerts: [authoredAlert(key, ~options={severity: Info})]}
      },
    }),
    bindMarker({
      id: "dark-ashes",
      eventKind: HeadMarker,
      match: {markerId: One("0065")},
      condition: isTarget,
      response: spread(),
    }),
    bindAbility({
      id: "aetherial-exchange",
      eventKind: ActionEffect,
      match: {abilityId: One("784D"), source, targetIndex: 0},
      alert: authoredAlert("oppositeTetheredSafespot"),
    }),
  ],
})
