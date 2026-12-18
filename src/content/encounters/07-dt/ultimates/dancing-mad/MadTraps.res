open EncounterDefinition
open! MadState
module Rules = MadRules
open MadPhase

let trapWave = (durationMs): trapWave =>
  if durationMs < 6000.0 {
    First
  } else if durationMs > 67000.0 {
    Second
  } else {
    Third
  }
let trapAction = (tether, wave: trapWave) =>
  switch (wave, tether->Null.toOption) {
  | (Third, Some(Idyllic)) => "trapSleep"
  | (Third, Some(Indulgent)) => "trapConfuse"
  | (Third, _) => "trapDebuffs"
  | _ => "trapKnockback"
  }
let recipients = (state: state, world: Input.world, wave) =>
  state.traps
  ->Dict.toArray
  ->Array.filter(((_, trap)) => trap.wave == wave)
  ->Array.partition(((id, _)) => world.player.matches(id))
let recipientAlert = (state: state, world, wave, preview) => {
  let (local, others) = recipients(state, world, wave)
  let personal = local->Array.length != 0
  let names = others->Array.map(((_, trap)) => trap.name)
  if !personal && names->Array.length == 0 {
    None
  } else {
    let action = preview ? "trapLater" : trapAction(state.image.tether, wave)
    let recipient = if !personal {
      "trapOthers"
    } else if names->Array.length == 0 {
      "trapSelf"
    } else {
      "trapSelfAndOthers"
    }
    let key = action == "trapKnockback" ? recipient : recipient ++ "Effect"
    let values = dict{"players": names->Array.join(", "), "action": action}
    let options = preview
      ? {...Rules.info, values}
      : {severity: personal ? Alert : Info, durationMs: 3900.0, values}
    Some(Rules.alerts([authoredAlert(key, ~options)]))
  }
}
let doubleTroubleTargets_updateState = ({state, event}: context) => {
  ...state,
  traps: Input.collect(
    state.traps,
    event.targetId,
    {name: event.target, wave: trapWave(event.durationMs)},
  ),
}
let doubleTroubleTargetRemoved_updateState = ({state, event}: context) => {
  ...state,
  traps: Input.remove(state.traps, event.targetId),
}
let doubleTroubleKnockback_postRun = ({state, event, world}: context) =>
  recipientAlert(state, world, trapWave(event.durationMs), false)
let doubleTroublePreview_condition = ({event} as context: context) => {
  let duration = event.durationMs
  inP1(context) && (duration >= 67000.0 || (duration >= 48000.0 && duration <= 50000.0))
}
let doubleTroublePreview_postRun = ({state, event, world}: context) =>
  recipientAlert(state, world, trapWave(event.durationMs), true)

let rules = [
  bindEffect({
    id: "double-trouble-targets",
    eventKind: GainsEffect,
    match: {effectId: One("13D6")},
    condition: inP1,
    updateState: doubleTroubleTargets_updateState,
  }),
  bindEffect({
    id: "double-trouble-target-removed",
    eventKind: LosesEffect,
    match: {effectId: One("13D6")},
    updateState: doubleTroubleTargetRemoved_updateState,
  }),
  Rules.effectDecision({
    id: "double-trouble-knockback",
    eventKind: GainsEffect,
    match: {effectId: One("13D6")},
    condition: inP1,
    suppressMs: Fixed(1000.0),
    delayMs: Computed(Rules.beforeExpiration(3900.0)),
    task: {cancelOn: endKefkaPhase},
    postRun: doubleTroubleKnockback_postRun,
  }),
  Rules.effectDecision({
    id: "double-trouble-preview",
    eventKind: GainsEffect,
    match: {effectId: One("13D6")},
    condition: doubleTroublePreview_condition,
    suppressMs: Fixed(1000.0),
    delayMs: Fixed(300.0),
    task: {cancelOn: endKefkaPhase},
    postRun: doubleTroublePreview_postRun,
  }),
]
