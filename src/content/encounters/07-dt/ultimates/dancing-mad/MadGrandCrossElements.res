open EncounterDefinition
open! MadState
module Rules = MadRules
module Cross = MadGrandCross
open MadPhase

let chaosElement = (cross: grandCross, element, durationMs, nowMs) => {
  let early = element == "entropy" ? durationMs > 46000.0 : durationMs > 83000.0
  let known = cross.truth->Dict.get(early ? "second" : "fourth")
  switch (known, cross.openedAtMs->Null.toOption, cross.recentChaos->Null.toOption) {
  | (None, None, Some(chaos)) if nowMs -. chaos.atMs >= 7000.0 && nowMs -. chaos.atMs <= 13000.0 =>
    Some(chaos.real)
  | _ => known
  }
}
let lateAssignment = (cross: grandCross, raidwide) => {
  let entropy = cross.elements->Dict.get("entropy")
  if raidwide && entropy != Some(false) {
    Some(authoredAlert("global.bigAoe", ~options={...Rules.info, durationMs: 5000.0}))
  } else {
    switch Cross.crossPersonalPlan(cross, Long) {
    | None =>
      raidwide
        ? Some(authoredAlert("global.bigAoe", ~options={...Rules.info, durationMs: 7000.0}))
        : None
    | Some(plan) =>
      let bomb = plan.bomb->Option.isSome
      let values = Cross.planValues(plan)
      if raidwide {
        let key = bomb ? "crossUpsurgeBomb" : "crossUpsurgePlan"
        Some(authoredAlert(key, ~options={...Rules.info, durationMs: 7000.0, values}))
      } else {
        let severity = entropy->Option.isNone ? Info : Alert
        let durationMs = entropy == Some(false) ? 4400.0 : 9100.0
        let key = bomb ? "crossPersonalBomb" : "crossPersonalAction"
        Some(authoredAlert(key, ~options={severity, durationMs, values}))
      }
    }
  }
}
let releasedElement = (state: state, element) => {
  let {charged, releasedAfterMs} = state.grandCross.mana
  switch (
    charged->Dict.get(element),
    state.magic.tells->Dict.get(element),
    state.magic.tellTimes->Dict.get(element),
  ) {
  | (Some(stored), Some(displayed), Some(time))
    if time > stored.observedAtMs &&
      releasedAfterMs
      ->Null.toOption
      ->Option.mapOr(true, releasedAfterMs => time >= releasedAfterMs) =>
    Some(displayed == stored.real)
  | _ => None
  }
}
let releasedTell = state =>
  switch (releasedElement(state, "ice"), releasedElement(state, "thunder")) {
  | (Some(ice), Some(thunder)) => Some(MadMysteryMagic.iceAndThunder(ice, thunder))
  | (Some(ice), None) => Some(ice ? "crossAvoidIce" : "crossIntoIce")
  | (None, Some(thunder)) => Some(thunder ? "crossAvoidThunder" : "crossIntoThunder")
  | _ => None
  }
let releaseCall = (state: state) =>
  switch (state.grandCross.elements->Dict.get("fluid"), releasedTell(state)) {
  | (Some(true), None) => Some(Rules.infoAlert("crossInDonut"))
  | (Some(true), Some(tell)) =>
    Some(
      Rules.alerts([
        authoredAlert("crossReleaseDonut", ~options={...Rules.info, values: dict{"tell": tell}}),
      ]),
    )
  | (_, Some(tell)) => Some(Rules.infoAlert(tell))
  | _ => None
  }

let grandCrossChaosElements_updateState = ({state, event, nowMs}: context) => {
  let element = event.effectId == "15AB" ? "entropy" : "fluid"
  let cross = state.grandCross
  switch chaosElement(cross, element, event.durationMs, nowMs) {
  | Some(truth) if cross.elements->Dict.get(element) != Some(truth) =>
    Cross.update(state, {...cross, elements: Input.collect(cross.elements, element, truth)})
  | _ => state
  }
}
let grandCrossElementPreparation_instance = (event: event) =>
  event.durationMs < 61000.0 ? "short" : "long"
let duration = ({event}: context) => event.durationMs
let grandCrossElementPreparation_postRun = ({state, event}: context) => {
  let short = event.durationMs < 61000.0
  state.grandCross.elements
  ->Dict.get(short ? "entropy" : "fluid")
  ->Option.map(real => {
    let key = real == short ? "global.baitPuddles" : "crossStackDonuts"
    Rules.alerts([authoredAlert(key, ~options={durationMs: 6900.0})])
  })
}
let late = raidwide =>
  ({state}: context) =>
    lateAssignment(state.grandCross, raidwide)->Option.map(alert => Rules.alerts([alert]))
let grandCrossLongDebuffs_delayMs = ({state, event}: context) =>
  event.durationMs +. (state.grandCross.elements->Dict.get("entropy") == Some(false) ? 4700.0 : 0.0)
let grandCrossFakeStraySpray_postRun = ({state}: context) =>
  state.grandCross.elements->Dict.get("fluid") == Some(false)
    ? Some(Rules.alert("crossMoveAway"))
    : None
let updateMana = (state: state, mana) => Cross.update(state, {...state.grandCross, mana})
let grandCrossChargeOpens_condition = ({state} as context: context) =>
  inP4(context) && !state.grandCross.mana.started
let grandCrossChargeOpens_updateState = ({state}: context) =>
  updateMana({...state, magic: initialMagic()}, {...state.grandCross.mana, started: true})
let grandCrossManaCharge_updateState = ({state}: context) =>
  state.grandCross.mana.started
    ? state
    : updateMana(state, {...state.grandCross.mana, started: true})
let grandCrossManaCharge_postRun = ({state, event}: context): option<Rules.decision> => {
  let element = event.effectId == "5CC" ? "ice" : "thunder"
  let mana = state.grandCross.mana
  switch (state.magic.tells->Dict.get(element), state.magic.tellTimes->Dict.get(element)) {
  | (Some(real), Some(observedAtMs)) if !(mana.charged->Dict.has(element)) =>
    let charged = Input.collect(mana.charged, element, {real, observedAtMs})
    Some({state: updateMana(state, {...mana, charged})})
  | _ => None
  }
}
let grandCrossChargedCast_condition = ({state, event} as context: context) =>
  inP4(context) && (event.abilityId == "C5DE" || state.grandCross.mana.started)
let grandCrossChargedCast_postRun = ({state, event}: context) => {
  let isIce = event.abilityId == "BA95"
  state.magic.tells
  ->Dict.get(isIce ? "ice" : "thunder")
  ->Option.map(tell => {
    let inward = isIce ? "crossIntoIce" : "crossIntoThunder"
    Rules.infoAlert(tell ? "crossAvoidTell" : inward)
  })
}
let grandCrossReleasePreparation_updateState = ({state, nowMs}: context) =>
  updateMana(state, {...state.grandCross.mana, releasedAfterMs: Null.make(nowMs)})
let grandCrossManaRelease_delayMs = ({event}: context) => event.castTimeMs +. 300.0
let grandCrossManaRelease_postRun = ({state}: context) => releaseCall(state)

let rules = [
  bindEffect({
    id: "grand-cross-chaos-elements",
    eventKind: GainsEffect,
    match: {effectId: Many(["15AB", "15AC"])},
    condition: inP4,
    updateState: grandCrossChaosElements_updateState,
  }),
  Rules.instanceEffect({
    id: "grand-cross-element-preparation",
    eventKind: GainsEffect,
    match: {effectId: One("15A7")},
    condition: inP4,
    instance: grandCrossElementPreparation_instance,
    suppressMs: Fixed(1000.0),
    delayMs: Computed(duration),
    task: {cancelOn: endKefkaPhase},
    postRun: grandCrossElementPreparation_postRun,
  }),
  bindAbilityDecision({
    id: "grand-cross-ultima-upsurge",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: One("C24A")},
    condition: inP4,
    postRun: late(true),
  }),
  Rules.effectDecision({
    id: "grand-cross-long-debuffs",
    eventKind: GainsEffect,
    match: {effectId: One("15AB")},
    condition: inP4,
    suppressMs: Fixed(100000.0),
    delayMs: Computed(grandCrossLongDebuffs_delayMs),
    task: {cancelOn: endKefkaPhase},
    postRun: late(false),
  }),
  Rules.effectDecision({
    id: "grand-cross-fake-stray-spray",
    eventKind: GainsEffect,
    match: {effectId: One("15AC")},
    condition: inP4,
    suppressMs: Fixed(100000.0),
    delayMs: Computed(duration),
    task: {cancelOn: endKefkaPhase},
    postRun: grandCrossFakeStraySpray_postRun,
  }),
  bindAbility({
    id: "grand-cross-charge-opens",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: One("BAA4")},
    condition: grandCrossChargeOpens_condition,
    updateState: grandCrossChargeOpens_updateState,
  }),
  Rules.effectDecision({
    id: "grand-cross-mana-charge",
    eventKind: GainsEffect,
    match: {effectId: Many(["5CC", "5CD"])},
    condition: inP4,
    updateState: grandCrossManaCharge_updateState,
    delayMs: Fixed(100.0),
    task: {cancelOn: endKefkaPhase},
    postRun: grandCrossManaCharge_postRun,
  }),
  bindAbilityDecision({
    id: "grand-cross-charged-cast",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: Many(["C5DE", "BA95"])},
    condition: grandCrossChargedCast_condition,
    postRun: grandCrossChargedCast_postRun,
  }),
  bindEffect({
    id: "grand-cross-release-preparation",
    eventKind: LosesEffect,
    match: {effectId: One("5CA"), target: kefka},
    condition: inP4,
    updateState: grandCrossReleasePreparation_updateState,
  }),
  bindAbilityDecision({
    id: "grand-cross-mana-release",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: One("BAA5")},
    condition: inP4,
    delayMs: Computed(grandCrossManaRelease_delayMs),
    task: {cancelOn: endKefkaPhase},
    postRun: grandCrossManaRelease_postRun,
  }),
]
