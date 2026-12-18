open EncounterDefinition
open! MadState
module Rules = MadRules
open! MadPhase

type personalKey = Shriek | Fork | Water | Bomb
type personalEffect = {set: crossSet, timing: crossDuration, key: personalKey}
let shriekGroup = (durationMs): crossSet => durationMs < 61000.0 ? First : Third
let durationKey = duration => duration == Short ? "short" : "long"
let personalEffect = (effectId, durationMs): option<personalEffect> =>
  if effectId == "15A7" {
    Some({set: shriekGroup(durationMs), timing: Short, key: Shriek})
  } else {
    let key = switch effectId {
    | "15A8" => Some(Fork)
    | "15A9" => Some(Water)
    | "15AA" => Some(Bomb)
    | _ => None
    }
    let waves: array<(crossSet, crossDuration, float)> = [
      (Third, Short, 36000.0),
      (First, Short, 51000.0),
      (Third, Long, 61000.0),
      (First, Long, 76000.0),
    ]
    switch (
      key,
      waves->Array.find(((_, _, duration)) => Compass.absolute(durationMs -. duration) < 2000.0),
    ) {
    | (Some(key), Some((set, timing, _))) => Some({set, timing, key})
    | _ => None
    }
  }

let tells = [
  ("first", Neo, 4900.0),
  ("second", Chaos, 10000.0),
  ("third", Neo, 19800.0),
  ("fourth", Chaos, 24900.0),
]
let truthSlot = (cross: grandCross, boss, nowMs) =>
  cross.openedAtMs
  ->Null.toOption
  ->Option.flatMap(start => {
    let elapsed = nowMs -. start
    tells
    ->Array.find(((_, enemy, atMs)) => enemy == boss && Compass.absolute(atMs -. elapsed) < 2000.0)
    ->Option.map(((slot, _, _)) => slot)
  })
let recoverNeoTruth = (cross: grandCross, set, nowMs) =>
  switch (cross.recentNeo->Null.toOption, cross.openedAtMs->Null.toOption) {
  // A fresh Neo Exdeath tell leads the matching personal effects by about nine seconds.
  | (Some(neo), None)
    if !(cross.truth->Dict.has(set)) &&
    nowMs -. neo.atMs >= 7000.0 &&
    nowMs -. neo.atMs <= 11500.0 =>
    Input.collect(cross.truth, set, neo.real)
  | _ => cross.truth
  }

let personalFor = (cross: grandCross, set) =>
  set == First ? cross.personal.first : cross.personal.third
let shrieksFor = (cross: grandCross, set) =>
  set == First ? cross.shrieks.first : cross.shrieks.third
let update = (state: state, grandCross: grandCross) => {...state, grandCross}
let recordPersonal = ({state, world, event, nowMs}: context) =>
  switch (personalEffect(event.effectId, event.durationMs), world.actor(Some(event.targetId)).id) {
  | (Some({set, key, timing}), Some(target)) =>
    let cross = state.grandCross
    let truth = recoverNeoTruth(cross, setKey(set), nowMs)
    let shrieks = if key == Shriek {
      let names = Input.collect(shrieksFor(cross, set), target, event.target)
      set == First ? {...cross.shrieks, first: names} : {...cross.shrieks, third: names}
    } else {
      cross.shrieks
    }
    let personal = if world.player.matches(target) {
      let previous = personalFor(cross, set)
      let entry = switch key {
      | Shriek => {...previous, shriek: true}
      | Fork => {...previous, fork: timing}
      | Water => {...previous, water: timing}
      | Bomb => {...previous, bomb: timing}
      }
      set == First ? {...cross.personal, first: entry} : {...cross.personal, third: entry}
    } else {
      cross.personal
    }
    update(state, {...cross, truth, shrieks, personal})
  | _ => state
  }

let movement = (personal: crossPersonal, real, timing) =>
  if personal.fork == Some(timing) {
    Some(real ? "spread" : "stack")
  } else if personal.water == Some(timing) {
    Some(real ? "stack" : "spread")
  } else {
    None
  }
let bombMovement = real => real ? "stop" : "move"
let earlyPersonal = (cross: grandCross, set) =>
  switch cross.truth->Dict.get(setKey(set)) {
  | None => authoredAlert("global.aoe", ~options=Rules.info)
  | Some(real) =>
    let personal = personalFor(cross, set)
    let bomb = bombMovement(real)
    if personal.shriek == Some(true) {
      let values = dict{"gaze": real ? "away" : "face", "bomb": bomb, "set": setKey(set)}
      authoredAlert("crossEarlyShriek", ~options={...Rules.info, values})
    } else {
      switch personal.fork->Option.orElse(personal.water)->Option.orElse(personal.bomb) {
      | None => authoredAlert("global.aoe", ~options=Rules.info)
      | Some(timing) =>
        let values = dict{
          "action": movement(personal, real, timing)->Option.getOr(bomb),
          "timing": durationKey(timing),
        }
        authoredAlert("crossEarlyPersonal", ~options={...Rules.info, values})
      }
    }
  }

type plan = {action: string, bomb: option<string>}
let crossPersonalPlan = (cross: grandCross, timing) => {
  let rec merge = (sets, plan: option<plan>) =>
    switch sets {
    | list{} => plan
    | list{set, ...rest} =>
      let personal = personalFor(cross, set)
      let hasTiming =
        personal.fork == Some(timing) ||
        personal.water == Some(timing) ||
        personal.bomb == Some(timing)
      let hasPersonal =
        personal.shriek->Option.isSome ||
        personal.fork->Option.isSome ||
        personal.water->Option.isSome ||
        personal.bomb->Option.isSome
      switch cross.truth->Dict.get(setKey(set)) {
      | None if hasTiming => None
      | Some(real) if hasPersonal =>
        let prior = plan->Option.mapOr("stack", plan => plan.action)
        let action = movement(personal, real, timing)->Option.getOr(prior)
        let bomb =
          personal.bomb == Some(timing)
            ? Some(bombMovement(real))
            : plan->Option.flatMap(plan => plan.bomb)
        merge(rest, Some({action, bomb}))
      | _ => merge(rest, plan)
      }
    }
  merge(list{First, Third}, None)
}
let planValues = (plan: plan) =>
  switch plan.bomb {
  | None => dict{"action": plan.action}
  | Some(bomb) => dict{"action": plan.action, "bomb": bomb}
  }

let floodCall = (cross: grandCross, id) =>
  switch (cross.wound->Null.toOption, cross.deathOrField->Null.toOption) {
  | (Some(wound), Some(deathOrField)) =>
    let real = id == "C392" || id == "C393"
    let blueLeft = id == "C3A2" || id == "C393"
    let keep = (deathOrField == Death) == real
    let blue = (wound == Blue) == keep
    let values = dict{
      "color": blue ? "blue" : "purple",
      "side": blue == blueLeft ? "left" : "right",
    }
    let (key, values) = switch crossPersonalPlan(cross, Short) {
    | None => ("crossFlood", values)
    | Some({action, bomb: None}) => ("crossFloodPlan", Input.collect(values, "action", action))
    | Some({action, bomb: Some(bomb)}) => (
        "crossFloodBomb",
        Input.collect(Input.collect(values, "action", action), "bomb", bomb),
      )
    }
    Some(authoredAlert(key, ~options={values: values}))
  | _ => None
  }
let shriekCall = (cross: grandCross, set, world: Input.world, early) =>
  cross.truth
  ->Dict.get(setKey(set))
  ->Option.map(real => {
    let players = shrieksFor(cross, set)->Dict.toArray
    let self = players->Array.some(((id, _)) => world.player.matches(id))
    let listed =
      players
      ->Array.filterMap(((id, name)) => name != "" && !world.player.matches(id) ? Some(name) : None)
      ->Array.join(", ")
    let targets = if self {
      listed == "" ? "you" : "withYou"
    } else if listed == "" {
      "unknown"
    } else {
      "others"
    }
    let values = dict{"gaze": real ? "away" : "face", "targets": targets, "players": listed}
    early
      ? authoredAlert("crossShriekLater", ~options={...Rules.info, values})
      : authoredAlert("crossShriek", ~options={durationMs: 3000.0, values})
  })

let localP4 = context => inP4(context) && isYou(context)
let grandCrossOpening_condition = ({state} as context: context) =>
  inP4(context) && state.grandCross.openedAtMs->Null.toOption->Option.isNone
let grandCrossOpening_updateState = ({state, nowMs}: context) =>
  update(state, {...state.grandCross, openedAtMs: Null.make(nowMs)})
let grandCrossTruth_updateState = ({state, event, nowMs}: context) =>
  switch crossTell(event.count) {
  | None => state
  | Some({enemy, real}) =>
    let cross = state.grandCross
    let observed = Null.make({atMs: nowMs, real})
    let truth =
      truthSlot(cross, enemy, nowMs)->Option.mapOr(cross.truth, slot =>
        Input.collect(cross.truth, slot, real)
      )
    update(
      state,
      enemy == Neo
        ? {...cross, truth, recentNeo: observed}
        : {...cross, truth, recentChaos: observed},
    )
  }
let grandCrossChaosOrder_postRun = ({state, event, nowMs}: context) =>
  switch state.grandCross.recentChaos->Null.toOption {
  | Some(truth) if nowMs -. truth.atMs <= 2500.0 =>
    let first = event.abilityId == "BB20"
    let values = dict{
      "element": truth.real == first ? "puddles" : "donuts",
      "timing": first ? "short" : "long",
    }
    Some(Rules.alerts([authoredAlert("crossChaosOrder", ~options={...Rules.info, values})]))
  | _ => None
  }
let eventDetail = (event: event) => personalEffect(event.effectId, event.durationMs)
let knownPersonalEffect = ({event} as context: context) =>
  localP4(context) && eventDetail(event)->Option.isSome
let grandCrossEarlyPersonal_instance = event =>
  eventDetail(event)->Option.mapOr("unknown", detail => setKey(detail.set))
let grandCrossEarlyPersonal_postRun = ({state, event}: context) =>
  eventDetail(event)->Option.map(detail =>
    Rules.alerts([earlyPersonal(state.grandCross, detail.set)])
  )

let grandCrossWound_updateState = ({state, event}: context) => {
  let cross = state.grandCross
  switch event.effectId {
  | "1317" | "15A5" => update(state, {...cross, wound: Null.make(Purple)})
  | "1318" | "15A6" => update(state, {...cross, wound: Null.make(Blue)})
  | "566" | "1558" => update(state, {...cross, deathOrField: Null.make(Death)})
  | _ => update(state, {...cross, deathOrField: Null.make(Field)})
  }
}
let grandCrossWound_postRun = ({state}: context): option<Rules.decision> => {
  let cross = state.grandCross
  switch (cross.wound->Null.toOption, cross.deathOrField->Null.toOption) {
  | (Some(wound), Some(deathOrField)) if !cross.woundAnnounced =>
    let values = dict{
      "wound": woundKey(wound),
      "deathOrField": deathOrField == Death ? "death" : "field",
    }
    Some({
      state: update(state, {...cross, woundAnnounced: true}),
      alerts: [authoredAlert("crossWound", ~options={...Rules.info, values})],
    })
  | _ => None
  }
}
let grandCrossFlood_postRun = ({state, event}: context) =>
  floodCall(state.grandCross, event.abilityId)->Option.map(alert => Rules.alerts([alert]))
let grandCrossShort_postRun = ({state}: context) =>
  crossPersonalPlan(state.grandCross, Short)->Option.map(plan => {
    let key = plan.bomb->Option.isNone ? "crossPersonalAction" : "crossPersonalBomb"
    Rules.alerts([authoredAlert(key, ~options={values: planValues(plan)})])
  })
let bombWave = event =>
  eventDetail(event)->Option.mapOr("unknown", detail =>
    setKey(detail.set) ++ ":" ++ durationKey(detail.timing)
  )
let grandCrossBombReminder_postRun = ({state, event}: context) =>
  eventDetail(event)
  ->Option.flatMap(detail => state.grandCross.truth->Dict.get(setKey(detail.set)))
  ->Option.map(truth => {
    let key = truth ? "crossStopEverything" : "crossKeepMoving"
    Rules.alerts([authoredAlert(key, ~options={durationMs: 3000.0})])
  })
let shriekInstance = (event: event) => setKey(shriekGroup(event.durationMs))
let grandCrossShriekPreview_delayMs = ({event}: context) =>
  shriekGroup(event.durationMs) == First ? 51100.0 : 61100.0
let shriekReminder = early =>
  ({state, event, world}: context) =>
    shriekCall(state.grandCross, shriekGroup(event.durationMs), world, early)->Option.map(alert =>
      Rules.alerts([alert])
    )

let rules = [
  bindAbility({
    id: "grand-cross-opening",
    eventKind: ActionEffect,
    match: {source: kefka, abilityId: One("C2DC")},
    condition: grandCrossOpening_condition,
    updateState: grandCrossOpening_updateState,
  }),
  bindEffect({
    id: "grand-cross-truth",
    eventKind: GainsEffect,
    match: {effectId: One("808")},
    condition: inP4,
    updateState: grandCrossTruth_updateState,
  }),
  bindAbility({
    id: "grand-cross-raidwide",
    eventKind: StartsUsing,
    match: {abilityId: One("BB14"), source: neoExdeath},
    delayMs: Computed(Rules.beforeCastEnds(5000.0)),
    task: {cancelOn: endKefkaPhase},
    response: aoe(),
  }),
  bindAbilityDecision({
    id: "grand-cross-chaos-order",
    eventKind: StartsUsing,
    match: {abilityId: Many(["BB20", "BB21"])},
    condition: inP4,
    delayMs: Fixed(1000.0),
    task: {cancelOn: endKefkaPhase},
    postRun: grandCrossChaosOrder_postRun,
  }),
  bindEffect({
    id: "grand-cross-personal",
    eventKind: GainsEffect,
    match: {effectId: Many(["15A7", "15A8", "15A9", "15AA"])},
    condition: inP4,
    updateState: recordPersonal,
  }),
  Instanced.effectDecision({
    id: "grand-cross-early-personal",
    eventKind: GainsEffect,
    match: {effectId: Many(["15A7", "15A8", "15A9", "15AA"])},
    condition: knownPersonalEffect,
    instance: grandCrossEarlyPersonal_instance,
    delayMs: Fixed(100.0),
    suppressMs: Fixed(2000.0),
    task: {cancelOn: endKefkaPhase},
    postRun: grandCrossEarlyPersonal_postRun,
  }),
  bindEffectDecision({
    id: "grand-cross-wound",
    eventKind: GainsEffect,
    match: {effectId: Many(["1317", "15A5", "1318", "15A6", "566", "1558", "1C6"])},
    condition: localP4,
    updateState: grandCrossWound_updateState,
    delayMs: Fixed(100.0),
    task: {cancelOn: endKefkaPhase},
    postRun: grandCrossWound_postRun,
  }),
  bindAbilityDecision({
    id: "grand-cross-flood",
    eventKind: StartsUsing,
    match: {source: neoExdeath, abilityId: Many(["C392", "C393", "C3A1", "C3A2"])},
    condition: inP4,
    postRun: grandCrossFlood_postRun,
  }),
  bindAbilityDecision({
    id: "grand-cross-short",
    eventKind: ActionEffect,
    match: {source: neoExdeath, abilityId: Many(["C394", "C395"])},
    condition: inP4,
    suppressMs: Fixed(100000.0),
    postRun: grandCrossShort_postRun,
  }),
  Instanced.effectDecision({
    id: "grand-cross-bomb-reminder",
    eventKind: GainsEffect,
    match: {effectId: One("15AA")},
    condition: knownPersonalEffect,
    instance: bombWave,
    suppressMs: Fixed(1000.0),
    delayMs: Computed(Rules.beforeExpiration(3000.0)),
    task: {cancelOn: endKefkaPhase},
    postRun: grandCrossBombReminder_postRun,
  }),
  Instanced.effectDecision({
    id: "grand-cross-shriek-preview",
    eventKind: GainsEffect,
    match: {effectId: One("15A7")},
    condition: inP4,
    instance: shriekInstance,
    suppressMs: Fixed(1000.0),
    delayMs: Computed(grandCrossShriekPreview_delayMs),
    task: {cancelOn: endKefkaPhase},
    postRun: shriekReminder(true),
  }),
  Instanced.effectDecision({
    id: "grand-cross-shriek-reminder",
    eventKind: GainsEffect,
    match: {effectId: One("15A7")},
    condition: inP4,
    instance: shriekInstance,
    suppressMs: Fixed(1000.0),
    delayMs: Computed(Rules.beforeExpiration(3000.0)),
    task: {cancelOn: endKefkaPhase},
    postRun: shriekReminder(false),
  }),
]
