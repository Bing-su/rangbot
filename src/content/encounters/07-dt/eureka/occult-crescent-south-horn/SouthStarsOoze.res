open EncounterDefinition
open! SouthHornState
module Rules = SouthHornRules

let colorSign = color => color == Red ? 1.0 : -1.0
let soakColor = stacks => stacks > 0.0 ? Blue : Red
let pattern = (patterns: patterns, color) => color == Red ? patterns.red : patterns.blue
let hasFourDirections = (patterns: patterns) =>
  patterns.red->Array.length == 4 && patterns.blue->Array.length == 4

let safeOozeSpots = (red, blue) =>
  switch (red, blue) {
  | (Some(red), Some(blue)) if red != blue && !isCardinal(red) && !isCardinal(blue) =>
    let openSpots = intercardinals->Array.filter(direction => direction != red && direction != blue)
    switch openSpots {
    | [first, second] if rotate8(first, 2.0) == second => [rotate8(first, 1.0)]
    | [first, second] if rotate8(second, 2.0) == first => [rotate8(second, 1.0)]
    | [_, _] => openSpots
    | _ => []
    }
  | _ => []
  }

let initialOozeCall = (ooze: ooze) =>
  switch (ooze.patterns.red->Array.get(0), ooze.patterns.blue->Array.get(0)) {
  | (Some(red), Some(blue)) =>
    let stacks = ooze.status->Null.toOption->Option.mapOr(0.0, evidence => evidence.stacks)
    let alert = if stacks == 0.0 {
      authoredAlert(
        "oozeFirstBoth",
        ~options={...Rules.info, values: dict{"red": red, "blue": blue}},
      )
    } else {
      let direction = soakColor(stacks) == Red ? red : blue
      authoredAlert("oozeSoak", ~options={...Rules.info, values: dict{"direction": direction}})
    }
    Some(alert)
  | _ => None
  }

let previewOozeRoute = (ooze: ooze, color) => {
  let stacks = ooze.status->Null.toOption->Option.mapOr(0.0, evidence => evidence.stacks)
  if stacks == 0.0 {
    switch pattern(ooze.patterns, color) {
    | [first, second, third, fourth] =>
      Some(
        explicitAlert({
          messageKey: "oozeColorRoute",
          severity: Info,
          durationMs: 3000.0,
          values: dict{
            "color": Text(colorKey(color)),
            "first": Text(first),
            "second": Text(second),
            "third": Text(third),
            "fourth": Text(fourth),
          },
        }),
      )
    | _ => None
    }
  } else if !hasFourDirections(ooze.patterns) || Compass.absolute(stacks) > 3.0 {
    None
  } else {
    let route = Array.fromInitializer(~length=4, index =>
      if Int.toFloat(index) < Compass.absolute(stacks) {
        pattern(ooze.patterns, soakColor(stacks))->Array.get(index)
      } else {
        safeOozeSpots(
          ooze.patterns.red->Array.get(index),
          ooze.patterns.blue->Array.get(index),
        )->Array.get(0)
      }
    )
    switch route {
    | [Some(first), Some(second), Some(third), Some(fourth)] =>
      Some(
        explicitAlert({
          messageKey: "oozeRoute",
          severity: Info,
          durationMs: 3000.0,
          values: dict{
            "first": Text(first),
            "second": Text(second),
            "third": Text(third),
            "fourth": Text(fourth),
          },
        }),
      )
    | _ => None
    }
  }
}

let inferredStacks = (ooze: ooze, damage: damage, hit) =>
  switch (ooze.status->Null.toOption, damage.baseline->Null.toOption) {
  | (Some(status), Some(baseline)) if hit && status == baseline =>
    Some(damage.colors->Array.reduce(baseline.stacks, (total, color) => total +. colorSign(color)))
  | (Some(status), _) => Some(status.stacks)
  | _ => None
  }

let nextOozeCall = (ooze: ooze, hit) =>
  switch (ooze.round->Null.toOption, ooze.damage->Null.toOption) {
  | (Some(index), Some(damage)) if index < 4 =>
    switch inferredStacks(ooze, damage, hit) {
    | Some(0.0) =>
      switch safeOozeSpots(
        ooze.patterns.red->Array.get(index),
        ooze.patterns.blue->Array.get(index),
      ) {
      | [first, second] =>
        Some(
          authoredAlert("oozeSafePair", ~options={values: dict{"first": first, "second": second}}),
        )
      | [first] => Some(authoredAlert("oozeDirection." ++ first))
      | _ => None
      }
    | Some(stacks) =>
      pattern(ooze.patterns, soakColor(stacks))
      ->Array.get(index)
      ->Option.map(direction =>
        authoredAlert("oozeSoak", ~options={values: dict{"direction": direction}})
      )
    | None => None
    }
  | _ => None
  }

let readOozeTell = ({event, state}: context): Rules.result => {
  let ooze = state.ooze
  let color = event.abilityId == "A5DF" ? Red : Blue
  let key = event.sourceId ++ ":" ++ event.actionSequence
  let previous = pattern(ooze.patterns, color)
  let {x, y} = event.sourceSnapshot
  if ooze.tellActions->Array.includes(key) || previous->Array.length >= 4 {
    None
  } else {
    let bearing = Input.point(x, y)->Option.flatMap(Compass.bearingRadians(starsCenter, _))
    switch bearing->Option.map(direction8) {
    | Some(direction) if !isCardinal(direction) =>
      let nextPattern = previous->Array.concat([direction])
      let patterns =
        color == Red ? {...ooze.patterns, red: nextPattern} : {...ooze.patterns, blue: nextPattern}
      let round = if hasFourDirections(patterns) && ooze.round->Null.toOption->Option.isNone {
        Null.make(0)
      } else {
        ooze.round
      }
      let next = {...ooze, patterns, round, tellActions: ooze.tellActions->Array.concat([key])}
      let first = patterns.red->Array.length == 1 && patterns.blue->Array.length == 1
      let alert = first ? initialOozeCall(next) : previewOozeRoute(next, color)
      Some({state: {...state, ooze: next}, alerts: alert->Option.mapOr([], alert => [alert])})
    | _ => None
    }
  }
}

let deadStarsFrozenFalloutStart_updateState = ({state}: context) => {
  ...state,
  ooze: {...initialOoze(), status: state.ooze.status, round: Null.make(0)},
}
let deadStarsOozeGain_condition = you
let deadStarsOozeGain_postRun = ({event, nowMs, state}: context): Rules.result => {
  let count = Input.parseInt(event.count, 16)
  if !ObservationFreshness.isSafeInteger(count) || count < 1.0 {
    None
  } else {
    let color = event.effectId == "1159" ? Red : Blue
    let status = {stacks: count *. colorSign(color), observedAt: nowMs}
    let announce =
      state.ooze.initial && state.ooze.status->Null.toOption->Option.isNone && count <= 3.0
    let alerts = if announce {
      let values = dict{
        "color": Text(colorKey(color)),
        "count": Numeric(count),
      }
      [withValues(authoredAlert("oozeInitialStacks", ~options=Rules.info), values)]
    } else {
      []
    }
    Some({state: {...state, ooze: {...state.ooze, status: Null.make(status)}}, alerts})
  }
}

let deadStarsOozeLoss_condition = you
let deadStarsOozeLoss_updateState = ({event, nowMs, state}: context) => {
  let lost = event.effectId == "1159" ? Red : Blue
  // A late removal of one color must leave the replacement color's stacks intact.
  switch state.ooze.status->Null.toOption {
  | Some({stacks}) if stacks != 0.0 && stacks *. colorSign(lost) < 0.0 => state
  | _ => {...state, ooze: {...state.ooze, status: Null.make({stacks: 0.0, observedAt: nowMs})}}
  }
}
let deadStarsOozeNextJump_updateState = ({state}: context) => {
  let round = state.ooze.round->Null.toOption->Option.map(round => round + 1)->Null.fromOption
  {...state, ooze: {...state.ooze, initial: false, round, damage: Null.null}}
}
let deadStarsOozeObserveDamage_updateState = ({event, state, world}: context) => {
  let prior = state.ooze.damage->Null.toOption
  let color = event.abilityId == "A5E3" ? Red : Blue
  let colors = prior->Option.mapOr([], prior => prior.colors)
  let hit = world.player.matches(event.targetId) && !(colors->Array.includes(color))
  let damage = {
    baseline: prior->Option.mapOr(state.ooze.status, prior => prior.baseline),
    colors: hit ? colors->Array.concat([color]) : colors,
  }
  {...state, ooze: {...state.ooze, initial: false, damage: Null.make(damage)}}
}
let deadStarsOozeAfterHit_condition = you
let asDecision = (alert): decision<state> => {alerts: [alert]}
let deadStarsOozeAfterHit_postRun = ({state}: context) =>
  nextOozeCall(state.ooze, true)->Option.map(asDecision)
let deadStarsOozeAfterDodge_postRun = ({state}: context) =>
  switch state.ooze.damage->Null.toOption {
  | Some({colors: []}) => nextOozeCall(state.ooze, false)->Option.map(asDecision)
  | _ => None
  }
let deadStarsOozeClear_updateState = ({state}: context) => {...state, ooze: initialOoze()}

let rules = [
  bindAbility({
    id: "dead-stars-frozen-fallout-start",
    eventKind: StartsUsing,
    match: {source: "Phobos", abilityId: One("A5DD")},
    updateState: deadStarsFrozenFalloutStart_updateState,
  }),
  bindEffectDecision({
    id: "dead-stars-ooze-gain",
    eventKind: GainsEffect,
    match: {effectId: Many(["1159", "115A"])},
    condition: deadStarsOozeGain_condition,
    postRun: deadStarsOozeGain_postRun,
  }),
  bindEffect({
    id: "dead-stars-ooze-loss",
    eventKind: LosesEffect,
    match: {effectId: Many(["1159", "115A"])},
    condition: deadStarsOozeLoss_condition,
    updateState: deadStarsOozeLoss_updateState,
  }),
  bindAbilitySourcesDecision({
    id: "dead-stars-ooze-tells",
    eventKind: ActionEffect,
    match: {sources: Many(["Phobos", "Triton"]), abilityId: Many(["A5DF", "A5E0"])},
    postRun: readOozeTell,
  }),
  bindAbility({
    id: "dead-stars-ooze-next-jump",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A5E3", "A5E4"])},
    suppressMs: Fixed(1000.0),
    updateState: deadStarsOozeNextJump_updateState,
  }),
  bindAbility({
    id: "dead-stars-ooze-observe-damage",
    eventKind: ActionEffect,
    match: {abilityId: Many(["A5E3", "A5E4"])},
    updateState: deadStarsOozeObserveDamage_updateState,
  }),
  bindAbilityDecision({
    id: "dead-stars-ooze-after-hit",
    eventKind: ActionEffect,
    match: {abilityId: Many(["A5E3", "A5E4"])},
    condition: deadStarsOozeAfterHit_condition,
    delayMs: Fixed(100.0),
    suppressMs: Fixed(1000.0),
    postRun: deadStarsOozeAfterHit_postRun,
  }),
  bindAbilityDecision({
    id: "dead-stars-ooze-after-dodge",
    eventKind: ActionEffect,
    match: {abilityId: Many(["A5E3", "A5E4"])},
    delayMs: Fixed(100.0),
    suppressMs: Fixed(1000.0),
    postRun: deadStarsOozeAfterDodge_postRun,
  }),
  bindAbility({
    id: "dead-stars-ooze-clear",
    eventKind: ActionEffect,
    match: {source: "Phobos", abilityId: One("A5E6")},
    updateState: deadStarsOozeClear_updateState,
  }),
]
