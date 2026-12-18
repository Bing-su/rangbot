open EncounterDefinition
open! DsrState
module Rules = DsrRules

let eyes = Many(["Left Eye", "Right Eye"])
let thunder = {abilityId: One("6B8F"), source: "Darkscale"}
let hasTarget = (players: array<player>, matches) => players->Array.some(({id}) => matches(id))
let deathMarker = context => markerId(context)->Option.flatMap(chainByMarker)
let personalChain = (group, mark, doom) => group ++ "." ++ markKey(mark) ++ (doom ? "WithDoom" : "")

let eyeBlue_condition = ({event, world}: context) => world.player.matches(event.sourceId)
let eyeRed_condition = eyeBlue_condition
let eyesDiveNumber_postRun = ({state}: context): Rules.decision => {
  let alerts = if state.eyeDive <= 4 {
    [
      withValues(
        authoredAlert("number", ~options=Rules.info),
        dict{"num": Numeric(Int.toFloat(state.eyeDive))},
      ),
    ]
  } else {
    []
  }
  {state: {...state, eyeDive: state.eyeDive + 1}, alerts}
}
let spearTankLb_condition = ({state, world}: context) =>
  state.phase == Rescue && world.player.isRole("tank")
let spearTankLb_guard = ({state}: context) => state.phase == Rescue

let wrathLeapAndCauterize_postRun = context =>
  switch markerId(context) {
  | Some(14.0) => Rules.alerts([authoredAlert("wrathLeap.leapOnYou", ~options={severity: Alarm})])
  | Some(20.0) =>
    Rules.alerts([authoredAlert("cauterizeMarker.diveOnYou", ~options={severity: Alarm})])
  | _ => {}
  }
let wrathThunderCollect_updateState = ({state, event}: context) =>
  if hasTarget(state.thunder, id => id == event.targetId) {
    state
  } else {
    {...state, thunder: state.thunder->Array.concat([playerTarget(event)])}
  }
let wrathThunderTargets_postRun = ({state}: context): Rules.decision => {
  let targets =
    state.thunder->Array.toSorted((left, right) => String.compare(left.name, right.name))
  let alerts = switch (targets->Array.get(0), targets->Array.get(1)) {
  | (Some(first), Some(second)) => [
      silentAlert(
        "thunderTargets.text",
        {...Rules.info, values: dict{"name1": first.name, "name2": second.name}},
      ),
    ]
  | _ => []
  }
  {state: {...state, thunder: []}, alerts}
}
let deathDoom_condition = ({state, event}: context) =>
  !hasTarget(state.doom, id => id == event.targetId)
let deathDoom_postRun = ({state, event, world}: context): Rules.decision => {
  let doom = state.doom->Array.concat([playerTarget(event)])
  let alerts = if world.player.matches(event.targetId) {
    [authoredAlert("doom.doomOnYou")]
  } else if doom->Array.length == 4 && !hasTarget(doom, world.player.matches) {
    [authoredAlert("doom.noDoom", ~options=Rules.info)]
  } else {
    []
  }
  {state: {...state, doom}, alerts}
}
let deathMarkers_condition = ({state}: context) => state.phase == ThordanReturn
let deathMarkers_postRun = ({state, event, world} as context: context): Rules.decision =>
  switch deathMarker(context) {
  | None => {}
  | Some(mark) =>
    let doom = hasTarget(state.doom, id => id == event.targetId)
    let target: markedPlayer = {id: event.targetId, name: event.target, mark}
    let deathChains = Input.collect(state.deathChains, event.targetId, target)
    {
      state: {...state, deathChains},
      alerts: world.player.matches(event.targetId)
        ? [authoredAlert(personalChain("deathShapes", mark, doom))]
        : [],
    }
  }
let deathUnmarked_condition = context =>
  deathMarkers_condition(context) && deathMarker(context)->Option.isSome
let deathUnmarked_postRun = ({state, world}: context): Rules.decision =>
  switch world.player.id {
  | Some(playerId) if !(state.deathChains->Dict.has(playerId)) =>
    let received = state.deathChains->Dict.valuesToArray
    let observed = received->Array.map(({mark}) => mark)->Set.fromArray
    let allMarks: array<chainMark> = [Circle, Triangle, Square, Cross]
    let missing = allMarks->Array.filter(mark => !(observed->Set.has(mark)))
    // A failed Death assignment leaves six recorded marks and one missing mark.
    switch missing {
    | [mark] if received->Array.length >= 6 =>
      let doom = hasTarget(state.doom, world.player.matches)
      Rules.alerts([
        authoredAlert(personalChain("deathMissing", mark, doom), ~options={severity: Alarm}),
      ])
    | _ => {}
    }
  | _ => {}
  }
let deathSharedNonDoom_condition = context => deathUnmarked_condition(context) && isYou(context)
let deathSharedNonDoom_postRun = ({state, world} as context: context): Rules.decision =>
  switch deathMarker(context) {
  | Some((Triangle | Square) as mark) =>
    let partner =
      state.deathChains
      ->Dict.valuesToArray
      ->Array.find(target => target.mark == mark && !world.player.matches(target.id))
    switch partner {
    | Some(partner) if !hasTarget(state.doom, id => world.player.matches(id) || id == partner.id) =>
      let key = mark == Triangle ? "deathUnexpected.doubleTriangle" : "deathUnexpected.doubleSquare"
      Rules.alerts([
        authoredAlert(key, ~options={severity: Alarm, values: dict{"player": partner.name}}),
      ])
    | _ => {}
    }
  | _ => {}
  }

let rules = [
  bindTether({
    id: "eye-blue",
    eventKind: Tether,
    match: {id: One("0033")},
    condition: eyeBlue_condition,
    alert: authoredAlert("blueEye.text"),
  }),
  bindTether({
    id: "eye-red",
    eventKind: Tether,
    match: {id: One("0034")},
    condition: eyeRed_condition,
    alert: authoredAlert("redEye.text", ~options={severity: Info}),
  }),
  bindAbilitySources({
    id: "eyes-dive",
    eventKind: StartsUsing,
    match: {abilityId: One("68C3"), sources: eyes},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("eyeDive.text", ~options={severity: Info}),
  }),
  bindExecution({
    id: "eyes-dive-number",
    eventKind: ActionExecution,
    match: {abilityId: One("68C4"), source: nidhogg},
    suppressMs: Fixed(1000.0),
    postRun: eyesDiveNumber_postRun,
  }),
  bindAbilitySources({
    id: "steep-in-rage",
    eventKind: StartsUsing,
    match: {abilityId: One("68BD"), sources: eyes},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("global.bigAoe"),
  }),
  bindAbility({
    id: "eyes-right-reminder",
    eventKind: StartsUsing,
    match: {abilityId: One("68BD"), source: "Left Eye"},
    delayMs: Computed(Rules.castTime),
    alert: authoredAlert("rightEye.text", ~options={severity: Info}),
  }),
  bindAbility({
    id: "spear-tank-lb",
    eventKind: StartsUsing,
    match: {abilityId: One("62E2"), source: "Ser Zephirin"},
    condition: spearTankLb_condition,
    delayMs: Fixed(7200.0),
    guard: spearTankLb_guard,
    alert: authoredAlert("limitBreak.text", ~options={severity: Alarm}),
  }),
  bindAbility({
    id: "wrath-twisting-dive",
    eventKind: ActionEffect,
    match: {abilityId: One("6B8B"), source: "Vedrfolnir"},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("twistingDive.text"),
  }),
  bindTether({
    id: "wrath-spiral-pierce",
    eventKind: Tether,
    match: {id: One("0005")},
    condition: isYou,
    alert: authoredAlert("pierce.text"),
  }),
  bindMarkerObserver({
    id: "wrath-leap-and-cauterize",
    eventKind: HeadMarker,
    condition: isYou,
    postRun: wrathLeapAndCauterize_postRun,
  }),
  bindAbility({
    id: "wrath-thunder-collect",
    eventKind: ActionEffect,
    match: thunder,
    updateState: wrathThunderCollect_updateState,
  }),
  bindAbility({
    id: "wrath-thunder-you",
    eventKind: ActionEffect,
    match: thunder,
    condition: isYou,
    delayMs: Fixed(2500.0),
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("thunder.text"),
  }),
  bindAbility({
    id: "wrath-thunder-targets",
    eventKind: ActionEffect,
    match: thunder,
    delayMs: Fixed(2800.0),
    suppressMs: Fixed(1000.0),
    postRun: wrathThunderTargets_postRun,
  }),
  bindEffect({
    id: "death-doom",
    eventKind: GainsEffect,
    match: {effectId: One("BA0")},
    condition: deathDoom_condition,
    postRun: deathDoom_postRun,
  }),
  bindMarkerObserver({
    id: "death-markers",
    eventKind: HeadMarker,
    condition: deathMarkers_condition,
    postRun: deathMarkers_postRun,
  }),
  bindMarkerObserver({
    id: "death-unmarked",
    eventKind: HeadMarker,
    condition: deathUnmarked_condition,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(5000.0),
    guard: deathMarkers_condition,
    postRun: deathUnmarked_postRun,
  }),
  bindMarkerObserver({
    id: "death-shared-non-doom",
    eventKind: HeadMarker,
    condition: deathSharedNonDoom_condition,
    delayMs: Fixed(500.0),
    guard: deathMarkers_condition,
    postRun: deathSharedNonDoom_postRun,
  }),
]
