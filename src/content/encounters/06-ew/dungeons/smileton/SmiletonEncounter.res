open EncounterDefinition

type color = {
  effectId: string,
  gainedAtMs: float,
  expiresAtMs: float,
  preparedUntilMs: Null.t<float>,
}
type state = {firstMixUntilMs: float, color: Null.t<color>, pendingMixUntilMs: float}
type clock = {nowMs: float}
type stateTime = {state: state, nowMs: float}
type castEvent = {castTimeMs: float}
type castContext = {event: castEvent, nowMs: float, state: state}
type colorEvent = {effectId: string, durationMs: float, targetId: string}
type colorContext = {event: colorEvent, nowMs: float, state: state, world: targetWorld}
type lossEvent = {effectId: string, targetId: string}
type lossContext = {event: lossEvent, state: state, world: targetWorld}

let face = "Face"
let faceCast = castFrom(face)
let smallFace = "Relatively Small Face"
let frameworkerCast = castFrom("Frameworker")
let cheese = "The Big Cheese"
let cheeseCast = castFrom(cheese)
let colors = Many(["ACB", "ACC"])
let info = {severity: Info}
let syncGraceMs = 2500.0
// Mixed Feelings follows Lines of Fire by 9.0–9.2s.
let preparedColorLifetimeMs = 9200.0 +. syncGraceMs
// When one use is missed, the next preparation and impact are at least 31.6s and 40.7s away.
let firstSkippedPreparationMs = 31600.0 -. syncGraceMs
let unpreparedColorLifetimeMs = 40700.0 -. syncGraceMs
let delayedPreparationStartMs = 36800.0 -. syncGraceMs
let delayedPreparationEndMs = 39700.0 +. syncGraceMs

let initialState = (): state => {firstMixUntilMs: 0.0, color: Null.null, pendingMixUntilMs: 0.0}

let freshColor = (color, nowMs, finish) =>
  nowMs < color.expiresAtMs &&
    color.preparedUntilMs->Null.mapOr(
      finish < color.gainedAtMs +. unpreparedColorLifetimeMs,
      until => nowMs < until,
    )

let mixedFeelings = ({event, nowMs, state}: castContext): decision<state> => {
  let finish = nowMs +. event.castTimeMs
  let message = switch state.color->Null.toOption {
  | Some(color) if freshColor(color, nowMs, finish) =>
    color.effectId == "ACB" ? "redFace" : "blueFace"
  | _ if nowMs < state.firstMixUntilMs => "eitherFace"
  | _ => "checkFaceColor"
  }
  {
    state: {
      firstMixUntilMs: 0.0,
      color: Null.null,
      pendingMixUntilMs: finish +. syncGraceMs,
    },
    alerts: [authoredAlert(message, ~options=info)],
  }
}

let prepareColor = ({nowMs, state}: stateTime) =>
  switch state.color->Null.toOption {
  | None => state
  | Some(color) =>
    let ageMs = nowMs -. color.gainedAtMs
    let belongsToNextUse =
      ageMs < firstSkippedPreparationMs ||
        (ageMs >= delayedPreparationStartMs && ageMs < delayedPreparationEndMs)
    if belongsToNextUse {
      let latest = nowMs +. preparedColorLifetimeMs
      let until = color.preparedUntilMs->Null.mapOr(latest, until => Math.min(until, latest))
      {...state, color: Null.make({...color, preparedUntilMs: Null.make(until)})}
    } else {
      {...state, color: Null.null}
    }
  }

let encounter = define({
  id: "ew-dungeon-smileton",
  zoneId: Zone("3D0"),
  initialState,
  triggers: [
    bindSystemLog({
      id: "face-arena-seal",
      eventKind: SystemLogMessage,
      match: {id: One("7DC"), param1: One("EBE")},
      // The first Mixed Feelings resolves at about +18.1s, before the next Lines of Fire.
      updateState: ({nowMs}: clock) => {...initialState(), firstMixUntilMs: nowMs +. 20000.0},
    }),
    faceCast("off-my-lawn", One("673E"), callout("oneRowKnockback", ~options=info)),
    faceCast("tempers-flare", One("6743"), aoe()),
    faceCast("heart-on-fire", One("6742"), tankBuster({})),
    bindEffect({
      id: "face-color-gain",
      eventKind: GainsEffect,
      match: {effectId: colors, source: smallFace},
      condition: ({event, world}: colorContext) =>
        isTarget({event: {targetId: event.targetId}, world}),
      updateState: ({event, nowMs, state}: colorContext) => {
        ...state,
        firstMixUntilMs: 0.0,
        color: Null.make({
          effectId: event.effectId,
          gainedAtMs: nowMs,
          expiresAtMs: nowMs +. event.durationMs,
          preparedUntilMs: Null.null,
        }),
      },
    }),
    bindEffect({
      id: "face-color-loss",
      eventKind: LosesEffect,
      match: {effectId: colors, source: smallFace},
      condition: ({event, world}: lossContext) =>
        isTarget({event: {targetId: event.targetId}, world}),
      updateState: ({event, state}: lossContext) =>
        state.color->Null.mapOr(false, color => color.effectId == event.effectId)
          ? {...state, color: Null.null}
          : state,
    }),
    bindAbility({
      // Retire the preceding preparation even when its cast and impact were missed.
      id: "lines-of-fire",
      eventKind: ActionEffect,
      match: {abilityId: One("6735"), source: face},
      updateState: prepareColor,
    }),
    bindAbility({
      id: "mixed-feelings",
      eventKind: StartsUsing,
      match: {abilityId: One("6738"), source: face},
      suppressMs: Fixed(1000.0),
      postRun: mixedFeelings,
    }),
    bindExecution({
      // A late target row from a paired cast must not discard a new color.
      id: "mixed-feelings-resolution",
      eventKind: ActionExecution,
      match: {abilityId: One("6738"), source: face},
      updateState: ({nowMs, state}: stateTime) => {
        firstMixUntilMs: 0.0,
        color: nowMs <= state.pendingMixUntilMs ? state.color : Null.null,
        pendingMixUntilMs: 0.0,
      },
    }),
    frameworkerCast("circular-saw", One("6745"), aoe()),
    frameworkerCast("steel-beam", One("6744"), tankBuster({})),
    cheeseCast("violent-discharge", One("6752"), aoe()),
    cheeseCast("disassembler-right", One("674F"), goRight()),
    cheeseCast("disassembler-left", One("6750"), goLeft()),
    cheeseCast("piercing-missile", One("6751"), tankBuster({})),
    onCast(
      "leveling-missile",
      {abilityId: One("6755"), source: cheese},
      spread(),
      ~options={condition: isTarget},
    ),
    cheeseCast("electric-arc", One("6753"), stack()),
  ],
})
