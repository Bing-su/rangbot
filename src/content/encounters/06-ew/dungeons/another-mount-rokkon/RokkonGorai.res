open EncounterDefinition
module Fight = RokkonState
module Input = CombatContext
module Stacks = RokkonStacks
type state = Fight.state
type context = Fight.context
type status = Fight.status

let boss = "Gorai the Uncaged"
let sparksEffects: effectMatch = {effectId: Many(["E17", "E18"])}
let limitCut = matchMarkers([("0150", 1), ("0151", 2), ("0152", 3), ("0153", 4)])

type step = {color: Fight.color, num: int}
let towerByEffect = dict{
  "E0D": {color: Orange, num: 1},
  "E0E": {color: Orange, num: 2},
  "E0F": {color: Orange, num: 3},
  "E10": {color: Orange, num: 4},
  "E11": {color: Blue, num: 1},
  "E12": {color: Blue, num: 2},
  "E13": {color: Blue, num: 3},
  "E14": {color: Blue, num: 4},
}
let malformedOrder = [1, 2, 3]
let malformedEffects: effectMatch = {
  effectId: Many(
    towerByEffect
    ->Dict.toArray
    ->Array.filterMap(((id, tower)) => malformedOrder->Array.includes(tower.num) ? Some(id) : None),
  ),
}
let towerColor = (effect: status) =>
  towerByEffect->Dict.get(effect.effectId)->Option.map(tower => tower.color)

let personalColor = (world: Input.world, tower: option<Fight.tower>): option<Fight.color> => {
  let matches = effect =>
    effect->Option.mapOr(false, (effect: status) => world.player.matches(effect.targetId))
  switch tower {
  | Some(tower) if matches(tower.blue) => Some(Blue)
  | Some(tower) if matches(tower.orange) => Some(Orange)
  | _ => None
  }
}

let rousingTower = (state: state, world, durationMs, num): decision<state> => {
  if num > 4 {
    {}
  } else {
    let nextState = {...state, towerStep: num}
    let number = Numeric(Int.toFloat(num))
    let alert = switch (
      personalColor(world, state.towers->Array.get(num - 1)),
      personalColor(world, state.towers->Array.get(num)),
    ) {
    | (Some(color), _) =>
      authoredAlert("coloredTower", ~options={durationMs: durationMs})->withValues(
        dict{"color": Text(Fight.colorKey(color)), "num": number},
      )
    | (_, Some(color)) =>
      authoredAlert("tetherThenTower", ~options={severity: Info, durationMs})->withValues(
        dict{
          "color": Text(Fight.colorKey(color)),
          "num": number,
          "next": Numeric(Int.toFloat(num + 1)),
        },
      )
    | _ =>
      authoredAlert("tetherNumber", ~options={severity: Info, durationMs})->withValues(
        dict{"num": number},
      )
    }
    {state: nextState, alerts: [alert]}
  }
}

let nextRousingTower = (state: state, nowMs) => {
  let counted = state.towerStep + 1
  switch state.rousingCastEndsMs->Null.toOption {
  | None => counted
  | Some(castEnd) =>
    // Bursts start 12 seconds after Malformed Prayer and repeat every six seconds.
    let timed = 2 + Float.toInt(Math.round((nowMs -. castEnd -. 12000.0) /. 6000.0))
    max(counted, timed)
  }
}

let sortedTowers = (effects: array<status>) =>
  malformedOrder->Array.flatMap(num =>
    effects->Array.filter(effect =>
      towerByEffect->Dict.get(effect.effectId)->Option.mapOr(false, tower => tower.num == num)
    )
  )
let assignmentsByPlayer = (effects: array<status>) => {
  let assignments = Map.make()
  effects->Array.forEach(effect => {
    let players = assignments->Map.get(effect.targetId)->Option.getOr([])
    assignments->Map.set(effect.targetId, players->Array.concat([effect]))
  })
  assignments->Map.values->Array.fromIterator
}

let malformedSetup = (state: state, world: Input.world): decision<state> => {
  let assignments = assignmentsByPlayer(state.malformed)
  let mine =
    assignments
    ->Array.find(effects =>
      effects->Array.get(0)->Option.mapOr(false, effect => world.player.matches(effect.targetId))
    )
    ->Option.mapOr([], sortedTowers)
  switch (mine, mine->Array.filterMap(towerColor)) {
  | ([_, _, _], [first, second, third]) =>
    let sorted = assignments->Array.map(sortedTowers)
    let mixed =
      sorted->Array.every(effects => effects->Array.map(towerColor)->Set.fromArray->Set.size == 2)
    let partner =
      sorted
      ->Array.filterMap(effects => effects->Array.get(0))
      ->Array.find(effect =>
        !world.player.matches(effect.targetId) && towerColor(effect) == Some(first)
      )
      ->Option.mapOr("???", effect => effect.target)
    let values = dict{
      "first": Fight.colorKey(first),
      "second": Fight.colorKey(second),
      "third": Fight.colorKey(third),
      "mixture": mixed ? "full" : "half",
    }
    {
      state: {...state, personalTowers: mine->Array.map(effect => effect.effectId)},
      alerts: [
        authoredAlert("malformedOrder", ~options={durationMs: 10000.0, values}),
        explicitAlert({
          messageKey: "malformedPartner",
          severity: Info,
          values: dict{"color": Text(Fight.colorKey(first)), "player": Text(partner)},
        }),
      ],
    }
  | _ => {diagnostic: InsufficientEvidence}
  }
}

let nextMalformedTower = (state: state, durationMs): decision<state> =>
  switch state.personalTowers
  ->Array.get(0)
  ->Option.flatMap(effect => towerByEffect->Dict.get(effect)) {
  | None => {}
  | Some(tower) =>
    let alert =
      authoredAlert("insideTower", ~options={durationMs: durationMs})->withValues(
        dict{"color": Text(Fight.colorKey(tower.color)), "num": Numeric(Int.toFloat(tower.num))},
      )
    {
      state: {
        ...state,
        personalTowers: state.personalTowers->Array.slice(
          ~start=1,
          ~end=state.personalTowers->Array.length,
        ),
      },
      alerts: [alert],
    }
  }

let sparksRound_updateState = ({state}: context) => {
  ...state,
  sparks: {round: state.sparks.round + 1, effects: [], second: Null.null},
}
let sparksStatus_updateState = ({state, event}: context) => {
  ...state,
  sparks: {...state.sparks, effects: Stacks.collectStatus(state.sparks.effects, event)},
}
let scurryingSparks_postRun = ({state, world, context}: context): decision<state> => {
  let order = context.options.stackOrder
  if state.sparks.round != 2 {
    switch Stacks.stackAssignments(state.sparks.effects, "E17", world, order) {
    | None => {}
    | Some(assignment) => {
        alerts: assignment.stack == Stack
          ? [assignment.info]
          : [Stacks.groupWarning(assignment.stack, ()), assignment.info],
      }
    }
  } else {
    switch Stacks.stackSequence(state.sparks.effects, "E17", "E18", world, order) {
    | None => {}
    | Some(groups) => {
        state: {...state, sparks: {...state.sparks, second: Null.make(groups.second)}},
        alerts: [Stacks.groupSequence(groups), groups.info],
      }
    }
  }
}
let sparksFollowup_postRun = ({state}: context): decision<state> =>
  switch state.sparks.second->Null.toOption {
  | None => {}
  | Some(group) => {
      state: {...state, sparks: {...state.sparks, second: Null.null}},
      alerts: [Stacks.groupWarning(group, ~severity=Info, ())],
    }
  }

let flintlock_delayMs = ({event}: context) => event.castTimeMs
let flintlock_postRun = (context: context): decision<state> => {
  let alert = if Fight.isYou(context) {
    authoredAlert("stayBehindTank")
  } else if context.world.player.isRole("tank") {
    authoredAlert("blockLaser", ~options={values: dict{"player": Input.targetName(context.event)}})
  } else {
    authoredAlert("avoidLaser")
  }
  {alerts: [alert]}
}

let rousingStatus_condition = ({state}: context) => state.towerStep == 0
let rousingStatus_updateState = ({event, state}: context) =>
  switch towerByEffect->Dict.get(event.effectId) {
  | None => state
  | Some(tower) =>
    let status = Stacks.status(event)
    let towers = state.towers->Array.mapWithIndex((previous, index) =>
      if index != tower.num - 1 {
        previous
      } else if tower.color == Blue {
        {...previous, blue: status}
      } else {
        {...previous, orange: status}
      }
    )
    {...state, towers}
  }

let rousingFirstTower_condition = rousingStatus_condition
let rousingFirstTower_postRun = ({state, event, nowMs, world}: context) =>
  rousingTower(
    {...state, rousingCastEndsMs: Null.make(nowMs +. event.castTimeMs)},
    world,
    15000.0,
    1,
  )

let directsFirstTower = (state: state) =>
  state.personalTowers
  ->Array.get(0)
  ->Option.flatMap(effect => towerByEffect->Dict.get(effect))
  ->Option.mapOr(false, tower => tower.num == 1)
let reincarnationTowers_postRun = ({state, nowMs, world}: context): decision<state> => {
  if state.personalTowers->Array.length > 0 {
    directsFirstTower(state) ? {} : nextMalformedTower(state, 2000.0)
  } else if state.towerStep == 0 || state.towerStep >= 4 {
    {}
  } else {
    rousingTower(state, world, 4000.0, nextRousingTower(state, nowMs))
  }
}

let fightingSpiritsLimitCut_postRun = ({event}: context): decision<state> =>
  switch limitCut.get(event.markerId) {
  | None => {}
  | Some(num) => {
      alerts: [
        authoredAlert("number", ~options={durationMs: 6000.0})->withValues(
          dict{"num": Numeric(Int.toFloat(num))},
        ),
      ],
    }
  }

let malformedStatus_condition = ({state}: context) => state.towerStep != 0
let malformedStatus_updateState = ({state, event}: context) => {
  ...state,
  malformed: Stacks.collectStatus(state.malformed, event),
}
let malformedReincarnation_postRun = ({state, world}: context) => malformedSetup(state, world)
let malformedFirstTower_postRun = ({state}: context): decision<state> =>
  directsFirstTower(state) ? nextMalformedTower(state, 4000.0) : {}

let rules = (idFor: CriterionActions.idFor) => [
  bindAbility({
    id: "sparks-round",
    eventKind: StartsUsing,
    match: {abilityId: One("8503"), source: boss},
    updateState: sparksRound_updateState,
  }),
  bindEffect({
    id: "sparks-status",
    eventKind: GainsEffect,
    match: sparksEffects,
    updateState: sparksStatus_updateState,
  }),
  bindEffect({
    id: "scurrying-sparks",
    eventKind: GainsEffect,
    match: sparksEffects,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(10000.0),
    postRun: scurryingSparks_postRun,
  }),
  bindExecution({
    id: "sparks-followup",
    eventKind: ActionExecution,
    match: {abilityId: Many([idFor("8505"), idFor("8506")])},
    suppressMs: Fixed(1000.0),
    postRun: sparksFollowup_postRun,
  }),
  bindAbility({
    id: "flintlock",
    eventKind: StartsUsing,
    match: {abilityId: One(idFor("8525")), source: boss},
    delayMs: Computed(flintlock_delayMs),
    postRun: flintlock_postRun,
  }),
  bindEffect({
    id: "rousing-status",
    eventKind: GainsEffect,
    match: {effectId: Many(Dict.keysToArray(towerByEffect))},
    condition: rousingStatus_condition,
    updateState: rousingStatus_updateState,
  }),
  bindAbility({
    id: "rousing-first-tower",
    eventKind: StartsUsing,
    match: {abilityId: One("8518"), source: boss},
    condition: rousingFirstTower_condition,
    postRun: rousingFirstTower_postRun,
  }),
  bindExecution({
    id: "reincarnation-towers",
    eventKind: ActionExecution,
    match: {abilityId: One(idFor("851B")), source: boss},
    postRun: reincarnationTowers_postRun,
  }),
  bindMarker({
    id: "fighting-spirits-limit-cut",
    eventKind: HeadMarker,
    match: {markerId: Many(limitCut.keys)},
    condition: Fight.isYou,
    postRun: fightingSpiritsLimitCut_postRun,
  }),
  bindEffect({
    id: "malformed-status",
    eventKind: GainsEffect,
    match: malformedEffects,
    condition: malformedStatus_condition,
    updateState: malformedStatus_updateState,
  }),
  bindEffect({
    id: "malformed-reincarnation",
    eventKind: GainsEffect,
    match: malformedEffects,
    condition: malformedStatus_condition,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(1000.0),
    postRun: malformedReincarnation_postRun,
  }),
  bindEffect({
    id: "malformed-first-tower",
    eventKind: LosesEffect,
    match: {effectId: Many(["E15", "E16"])},
    condition: Fight.isYou,
    postRun: malformedFirstTower_postRun,
  }),
]
