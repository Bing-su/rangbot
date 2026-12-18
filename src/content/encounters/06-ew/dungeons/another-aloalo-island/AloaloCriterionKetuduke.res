open EncounterDefinition
module Fight = AloaloCriterionState
module Input = CombatContext
module Evidence = AloaloCriterionEvidence
module Compass = CompassGeometry
type state = Fight.state
type context = Fight.context
type ketuduke = Fight.ketuduke

let source = "Ketuduke"
let crystalsMatch: combatantMatch = {npcNameId: One("12607")}
let bubbleNet: effectMatch = {effectId: Many(["ECC", "E9F"])}
let hydroBuff: castMatch = {abilityId: Many(["8AB8", "8AB4"]), source}
type blankSpeech = {messageKey: string, severity: severity}
external withoutSpeech: blankSpeech => authoredAlert = "%identity"

type axes = {horizontal: array<Fight.crystal>, vertical: array<Fight.crystal>}
let crystalAxes = (crystals: array<Fight.crystal>): option<axes> => {
  let (horizontal, vertical) = crystals->Array.partition(crystal => crystal.horizontal)
  horizontal->Array.length == 2 && vertical->Array.length == 2 ? Some({horizontal, vertical}) : None
}
let fettersWarning = (ketuduke: ketuduke, spread) =>
  switch crystalAxes(ketuduke.crystals) {
  | Some({horizontal: [first, _], vertical}) =>
    let split = vertical->Array.every(crystal => Compass.absolute(crystal.x -. first.x) >= 1.0)
    let key = switch (spread, split) {
    | (true, true) => "fettersSpreadSplit"
    | (true, false) => "fettersSpreadColumn"
    | (false, true) => "fettersStackSplit"
    | _ => "fettersStackColumn"
    }
    [withoutSpeech({messageKey: key, severity: Info})]
  | _ => []
  }

let hydroPosition = (ketuduke: ketuduke, world: Input.world, spread) =>
  switch ketuduke.buff->Null.toOption {
  | None => []
  | Some(buff) =>
    let grouping = spread ? "spread" : "stack"
    let values = dict{"buff": Fight.buffKey(buff), "grouping": grouping}
    let key = switch ketuduke.buffPartner->Null.toOption {
    | Some(partner)
      if !Evidence.standardParty(world) ||
      world.player.isRole("dps") != Evidence.isDps(world, partner.id) =>
      values->Dict.set("player", partner.name)
      "bubbleNetMechPartner"
    | _ => "bubbleNetMech"
    }
    let alert = authoredAlert(key, ~options={durationMs: 10000.0, values})
    let extra =
      buff == Bubble
        ? [withoutSpeech({messageKey: "bubbleAnything", severity: Info})]
        : fettersWarning(ketuduke, spread)
    [alert]->Array.concat(extra)
  }

type outcome = {ketuduke: ketuduke, alerts: array<authoredAlert>}
let bubbles = (ketuduke: ketuduke, world: Input.world): outcome =>
  switch ketuduke.net->Array.find(effect => world.player.matches(effect.id)) {
  | None => {ketuduke: {...ketuduke, net: [], buff: Null.null, buffPartner: Null.null}, alerts: []}
  | Some(effect) =>
    let buff: Fight.buff = effect.effectId == "ECC" ? Fetters : Bubble
    let partner =
      ketuduke.net->Array.find(other =>
        effect.effectId == other.effectId && !world.player.matches(other.id)
      )
    let alerts = if ketuduke.crystalRound == 1 || ketuduke.crystalRound == 4 {
      []
    } else {
      let values = dict{
        "buff": Fight.buffKey(buff),
        "player": partner->Option.mapOr("???", partner => partner.name),
      }
      [authoredAlert("bubbleWith", ~options={values: values})]
    }
    {
      ketuduke: {
        ...ketuduke,
        net: [],
        buff: Null.make(buff),
        buffPartner: partner->Null.fromOption,
      },
      alerts,
    }
  }

let hydroRoleWarning = (ketuduke: ketuduke, world): outcome => {
  let cleared = {...ketuduke, stackTargets: []}
  switch ketuduke.stackTargets {
  | [first, second]
    if Evidence.standardParty(world) &&
    Evidence.isDps(world, first.id) != Evidence.isDps(world, second.id) =>
    let key = switch ketuduke.first->Null.toOption {
    | Some(Stack) => "roleStacksThenSpread"
    | Some(Spread) => "spreadThenRoleStacks"
    | None => "roleStacks"
    }
    {
      ketuduke: {...cleared, roleStacks: true},
      alerts: [authoredAlert(key, ~options={severity: Alarm})],
    }
  | _ => {ketuduke: cleared, alerts: []}
  }
}

let nextHydroBuff = (ketuduke: ketuduke, world, spread): outcome => {
  let hydroRound = ketuduke.hydroRound + 1
  let double = hydroRound == 2 || hydroRound == 5
  let grouping: Fight.grouping = spread ? Spread : Stack
  let next = {
    ...ketuduke,
    hydroRound,
    first: double ? Null.make(grouping) : Null.null,
    roleStacks: false,
    stackTargets: [],
  }
  let alerts = if double {
    [authoredAlert(spread ? "global.spreadThenStack" : "global.stackThenSpread")]
  } else if hydroRound == 1 || hydroRound == 6 {
    hydroPosition(next, world, spread)
  } else {
    []
  }
  {ketuduke: next, alerts}
}

let springCrystals_updateState = ({state}: context) => {
  ...state,
  ketuduke: {...state.ketuduke, crystalRound: state.ketuduke.crystalRound + 1},
}
let saturateCleanup_updateState = ({state}: context) => {
  ...state,
  ketuduke: {...state.ketuduke, crystals: []},
}
let springCrystalCollect_updateState = ({state, event}: context) =>
  switch (Input.point(event.x, event.y), event.heading) {
  | (Some(point), Compass.Measured(heading))
    if !(state.ketuduke.crystals->Array.some(crystal => crystal.id == event.id)) =>
    let crystal: Fight.crystal = {
      id: event.id,
      x: point.x,
      y: point.y,
      horizontal: Compass.absolute(heading) < 0.1,
    }
    {
      ...state,
      ketuduke: {...state.ketuduke, crystals: state.ketuduke.crystals->Array.concat([crystal])},
    }
  | _ => state
  }

let springCrystalsSecond_condition = ({state}: context) =>
  state.ketuduke.crystalRound == 2 && state.ketuduke.crystals->Array.length == 4
let springCrystalsSecond_postRun = ({state}: context): decision<state> =>
  switch crystalAxes(state.ketuduke.crystals) {
  | None => {}
  | Some(axes) =>
    let key = if axes.vertical->Array.some(crystal => Compass.absolute(crystal.y) > 10.0) {
      "eastWestSafe"
    } else if axes.horizontal->Array.some(crystal => Compass.absolute(crystal.x) > 10.0) {
      "northSouthSafe"
    } else {
      "cornersSafe"
    }
    {alerts: [authoredAlert(key)]}
  }

let bubbleNetStart_updateState = ({state}: context) => {
  ...state,
  ketuduke: {...state.ketuduke, net: [], buff: Null.null, buffPartner: Null.null},
}
let bubbleNetCollect_updateState = ({state, event}: context) => {
  ...state,
  ketuduke: {...state.ketuduke, net: Evidence.addStatus(state.ketuduke.net, event)},
}
let foamyFettersBubbleWeave_delayMs = ({state}: context) =>
  state.ketuduke.net->Array.length == 4 ? 0.0 : 500.0
let foamyFettersBubbleWeave_postRun = ({state, world}: context): decision<state> =>
  if state.ketuduke.net->Array.length == 0 {
    {}
  } else {
    let result = bubbles(state.ketuduke, world)
    {state: {...state, ketuduke: result.ketuduke}, alerts: result.alerts}
  }

let hydroBuff_postRun = ({state, event, world, nowMs}: context): decision<state> => {
  let result = nextHydroBuff(state.ketuduke, world, event.abilityId == "8AB8")
  let cast: Fight.hydroCast = {
    abilityId: event.abilityId,
    expiresAtMs: nowMs +. event.castTimeMs +. 2500.0,
  }
  {
    state: {...state, ketuduke: {...result.ketuduke, hydroCast: Null.make(cast)}},
    alerts: result.alerts,
  }
}
let hydroBuffEffect_postRun = ({state, event, world, nowMs}: context): decision<state> => {
  let action = Input.executionKey(event)
  if state.ketuduke.hydroEffect->Null.toOption == Some(action) {
    {}
  } else {
    let confirmed =
      state.ketuduke.hydroCast
      ->Null.toOption
      ->Option.mapOr(false, cast => cast.abilityId == event.abilityId && nowMs <= cast.expiresAtMs)
    let ketuduke = {...state.ketuduke, hydroCast: Null.null, hydroEffect: Null.make(action)}
    if confirmed {
      {state: {...state, ketuduke}}
    } else {
      let result = nextHydroBuff(ketuduke, world, event.abilityId == "8AB8")
      {state: {...state, ketuduke: result.ketuduke}, alerts: result.alerts}
    }
  }
}
let hydroDoubleSecondBuff_updateState = ({state, event}: context) => {
  // Only rounds two and five have a second buff. It also confirms a missed primary buff.
  let hydroRound = switch state.ketuduke.hydroRound {
  | 1 => 2
  | 4 => 5
  | round => round
  }
  let first: Fight.grouping = event.abilityId == "8AB5" ? Spread : Stack
  {...state, ketuduke: {...state.ketuduke, hydroRound, first: Null.make(first)}}
}
let hydroDoubleFollowup_condition = (table: matchTable<Fight.grouping>) =>
  ({state, event}: context) =>
    switch table.get(event.abilityId) {
    | Some(group) => state.ketuduke.first->Null.toOption == Some(group)
    | None => false
    }
let hydroDoubleFollowup_postRun = ({state}: context): decision<state> => {
  let grouping = state.ketuduke.roleStacks ? "roleStacks" : "global.stackMarker"
  let key = state.ketuduke.first->Null.toOption == Some(Fight.Stack) ? "global.spread" : grouping
  {alerts: [authoredAlert(key, ~options={severity: Info})]}
}

let hydrofallStackCollect_updateState = ({state, event}: context) => {
  let stackTargets = Evidence.addMember(state.ketuduke.stackTargets, event.targetId, event.target)
  {...state, ketuduke: {...state.ketuduke, stackTargets}}
}
let hydrofallRoleStack_delayMs = ({state}: context) =>
  state.ketuduke.stackTargets->Array.length == 2 ? 0.0 : 500.0
let hydrofallRoleStack_postRun = ({state, world}: context): decision<state> =>
  if state.ketuduke.stackTargets->Array.length == 0 {
    {}
  } else {
    let result = hydroRoleWarning(state.ketuduke, world)
    {state: {...state, ketuduke: result.ketuduke}, alerts: result.alerts}
  }

let stackGroup = (ketuduke: ketuduke) => ketuduke.roleStacks ? "roles" : "stack"
let twintides_postRun = (table: matchTable<Fight.range>) =>
  ({state, event}: context): decision<state> =>
    switch table.get(event.abilityId) {
    | None => {}
    | Some(tide) =>
      let values = dict{
        "first": tide == In ? "out" : "in",
        "second": Fight.rangeKey(tide),
        "group": stackGroup(state.ketuduke),
      }
      {
        state: {...state, ketuduke: {...state.ketuduke, twintide: Null.make(tide)}},
        alerts: [authoredAlert("twintides", ~options={values: values})],
      }
    }
let twintidesFollowup_postRun = ({state}: context): decision<state> =>
  switch state.ketuduke.twintide->Null.toOption {
  | None => {}
  | Some(range) =>
    let values = dict{"range": Fight.rangeKey(range), "group": stackGroup(state.ketuduke)}
    {
      state: {...state, ketuduke: {...state.ketuduke, twintide: Null.null}},
      alerts: [authoredAlert("twintidesFollowup", ~options={severity: Info, values})],
    }
  }
let angrySeas_postRun = ({state}: context): decision<state> => {
  let alert = switch state.ketuduke.first->Null.toOption {
  | None => authoredAlert("global.knockback")
  | Some(first) =>
    let group = first == Spread ? "spread" : stackGroup(state.ketuduke)
    authoredAlert("angrySeas", ~options={values: dict{"group": group}})
  }
  {alerts: [alert]}
}

let rules = (savage, idFor: CriterionActions.idFor) => {
  let hydroHits: matchTable<Fight.grouping> = CriterionActions.actionTable(
    savage,
    [(("8ABA", "8ADF"), Fight.Spread), (("8AB7", "8ADE"), Fight.Stack)],
  )
  let twintides: matchTable<Fight.range> = CriterionActions.actionTable(
    savage,
    [(("8ACC", "8AE7"), Fight.In), (("8ACE", "8AE9"), Fight.Out)],
  )
  [
    bindAbility({
      id: "spring-crystals",
      eventKind: StartsUsing,
      match: {abilityId: One("8AA8"), source},
      updateState: springCrystals_updateState,
    }),
    bindAbility({
      id: "saturate-cleanup",
      eventKind: StartsUsing,
      match: {abilityId: Many([idFor("8AAB"), idFor("8AAC")])},
      updateState: saturateCleanup_updateState,
    }),
    bindCombatant({
      id: "spring-crystal-collect",
      eventKind: AddedCombatant,
      match: crystalsMatch,
      updateState: springCrystalCollect_updateState,
    }),
    bindCombatant({
      id: "spring-crystals-second",
      eventKind: AddedCombatant,
      match: crystalsMatch,
      condition: springCrystalsSecond_condition,
      delayMs: Fixed(5000.0),
      postRun: springCrystalsSecond_postRun,
    }),
    bindAbility({
      id: "bubble-net-start",
      eventKind: StartsUsing,
      match: {abilityId: Many(["8AAD", "8AC5"]), source},
      updateState: bubbleNetStart_updateState,
    }),
    bindEffect({
      id: "bubble-net-collect",
      eventKind: GainsEffect,
      match: bubbleNet,
      updateState: bubbleNetCollect_updateState,
    }),
    bindEffect({
      id: "foamy-fetters-bubble-weave",
      eventKind: GainsEffect,
      match: bubbleNet,
      delayMs: Computed(foamyFettersBubbleWeave_delayMs),
      postRun: foamyFettersBubbleWeave_postRun,
    }),
    bindAbility({
      id: "hydro-buff",
      eventKind: StartsUsing,
      match: hydroBuff,
      postRun: hydroBuff_postRun,
    }),
    bindAbility({
      id: "hydro-buff-effect",
      eventKind: ActionEffect,
      match: hydroBuff,
      postRun: hydroBuffEffect_postRun,
    }),
    bindAbility({
      id: "hydro-double-second-buff",
      eventKind: ActionEffect,
      match: {abilityId: Many(["8C6D", "8AB5"]), source},
      updateState: hydroDoubleSecondBuff_updateState,
    }),
    bindAbility({
      id: "hydro-double-followup",
      eventKind: ActionEffect,
      match: {abilityId: Many(hydroHits.keys), source},
      condition: hydroDoubleFollowup_condition(hydroHits),
      suppressMs: Fixed(10000.0),
      postRun: hydroDoubleFollowup_postRun,
    }),
    bindEffect({
      id: "hydrofall-stack-collect",
      eventKind: GainsEffect,
      match: {effectId: One("EA3")},
      updateState: hydrofallStackCollect_updateState,
    }),
    bindEffect({
      id: "hydrofall-role-stack",
      eventKind: GainsEffect,
      match: {effectId: One("EA3")},
      delayMs: Computed(hydrofallRoleStack_delayMs),
      postRun: hydrofallRoleStack_postRun,
    }),
    bindAbility({
      id: "twintides",
      eventKind: StartsUsing,
      match: {abilityId: Many(twintides.keys), source},
      postRun: twintides_postRun(twintides),
    }),
    bindAbility({
      id: "twintides-followup",
      eventKind: ActionEffect,
      match: {abilityId: One(idFor("8ABC")), source},
      suppressMs: Fixed(5000.0),
      postRun: twintidesFollowup_postRun,
    }),
    bindAbility({
      id: "angry-seas",
      eventKind: StartsUsing,
      match: {abilityId: One(idFor("8AC1")), source},
      postRun: angrySeas_postRun,
    }),
  ]
}
