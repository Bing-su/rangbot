open EncounterDefinition
module Fight = RokkonState
module Input = CombatContext
module Stacks = RokkonStacks
module Thrall = RokkonThrallPosition
type context = Fight.context
type state = Fight.state

let boss = "Shishio"
let yuki = "Shishu Yuki"
let rairinMatch: combatantMatch = {npcNameId: One("12430")}
let wailEffects: effectMatch = {effectId: Many(["DEB", "DEC"]), source: boss}
let center: CompassGeometry.point = {x: 0.0, y: -100.0}

let barrelingSmash_postRun = (context: context): decision<state> => {
  let alert = Fight.isYou(context)
    ? authoredAlert("chargeOnYou", ~options={severity: Alarm})
    : authoredAlert("chargeOn", ~options={values: dict{"player": Input.targetName(context.event)}})
  {alerts: [alert]}
}
let yukiAuto_updateState = ({state}: context) => {...state, yukiAttacked: true}
let yukiSwipes_postRun = swipe =>
  ({state, event}: context): decision<state> => {
    let right = event.abilityId == swipe
    let key = if state.yukiAttacked {
      right ? "global.goLeft" : "global.goRight"
    } else if right {
      "global.direction.E"
    } else {
      "global.direction.W"
    }
    {alerts: [authoredAlert(key)]}
  }
let smokeaterCount_postRun = reset =>
  ({state, event}: context): decision<state> => {
    let action = Input.executionKey(event)
    if state.smokeaterAction->Null.toOption == Some(action) {
      {}
    } else {
      let smokeaters = event.abilityId == reset ? 1 : min(state.smokeaters + 1, 3)
      {
        state: {...state, smokeaters, smokeaterAction: Null.make(action)},
        alerts: [
          explicitAlert({
            messageKey: "number",
            severity: Info,
            values: dict{"num": Numeric(Int.toFloat(smokeaters))},
          }),
        ],
      }
    }
  }

let noblePursuit_postRun = ({state, event}: context): decision<state> =>
  switch Input.point(event.x, event.y) {
  | Some(point) if !(state.rairin->Array.some(rairin => rairin.id == event.id)) =>
    let rairin = state.rairin->Array.concat([{Fight.id: event.id, x: point.x, y: point.y}])
    let next = {...state, rairin}
    switch rairin {
    | [_, _, third, fourth] =>
      let diagonal = CompassGeometry.absolute(fourth.x) < 18.0
      let direction = third.x > 0.0 ? diagonal ? "SW" : "NW" : diagonal ? "SE" : "NE"
      {state: next, alerts: [authoredAlert("global.direction." ++ direction)]}
    | _ => {state: next}
    }
  | _ => {}
  }

let wailingRound_updateState = ({state}: context) => {
  ...state,
  wailing: Fight.emptyWailing(state.wailing.round + 1),
}
let wailingFirstImpact_condition = ({state}: context) => state.wailing.round == 0
let wailingFirstImpact_updateState = ({state}: context) => {
  ...state,
  wailing: {...state.wailing, round: 1},
}
let wailingStatus_updateState = ({state, event}: context) => {
  ...state,
  wailing: {...state.wailing, effects: Stacks.collectStatus(state.wailing.effects, event)},
}
let firstWailing_condition = ({state}: context) => state.wailing.round == 1
let wailingSequence = ({state, world, context}: context) =>
  Stacks.stackSequence(state.wailing.effects, "DEC", "DEB", world, context.options.stackOrder)

let firstWailing_postRun = (context: context): decision<state> =>
  switch wailingSequence(context) {
  | None => {}
  | Some(groups) =>
    let state = context.state
    {
      state: {
        ...state,
        wailing: {
          ...state.wailing,
          first: Null.make(groups.first),
          second: Null.make(groups.second),
        },
      },
      alerts: [Stacks.groupSequence(groups), groups.info],
    }
  }

let vortexOfTheThunderEye_postRun = (towards, spread, stack) =>
  (context: context): decision<state> =>
    switch wailingSequence(context) {
    | None => {}
    | Some(groups) =>
      let state = context.state
      let firstRange: Fight.range = context.event.abilityId == towards ? In : Out
      let secondRange: Fight.range = firstRange == In ? Out : In
      let vortex: Fight.vortex = {
        range: secondRange,
        firstImpactId: groups.first == Spread ? spread : stack,
      }
      let values = dict{
        "firstRange": Fight.rangeKey(firstRange),
        "secondRange": Fight.rangeKey(secondRange),
        "first": Fight.groupKey(groups.first),
        "second": Fight.groupKey(groups.second),
      }
      {
        state: {
          ...state,
          wailing: {
            ...state.wailing,
            first: Null.make(groups.first),
            second: Null.make(groups.second),
            vortex: Null.make(vortex),
          },
        },
        alerts: [
          authoredAlert("vortexSequence", ~options={durationMs: 7000.0, values}),
          groups.info,
        ],
      }
    }

let thunderEyeFollowup_postRun = ({state, event}: context): decision<state> => {
  let wailing = state.wailing
  switch (wailing.second->Null.toOption, wailing.vortex->Null.toOption) {
  | (Some(second), Some(vortex)) =>
    let alert =
      event.abilityId == vortex.firstImpactId
        ? [
            authoredAlert(
              "vortexFollowup",
              ~options={
                severity: Info,
                values: dict{
                  "range": Fight.rangeKey(vortex.range),
                  "group": Fight.groupKey(second),
                },
              },
            ),
          ]
        : []
    {
      state: {
        ...state,
        wailing: {...wailing, first: Null.null, second: Null.null, vortex: Null.null},
      },
      alerts: alert,
    }
  | _ => {}
  }
}

let thrallCollect_updateState = ({state, event, world}: context) => {
  let reference = world.actor(Some(event.sourceId)).reference
  switch reference->Null.toOption {
  | Some(actor)
    if !(
      state.thralls->Array.some(reference =>
        reference->Null.toOption->Option.mapOr(false, other => other.id == actor.id)
      )
    ) => {...state, thralls: state.thralls->Array.concat([reference])}
  | _ => state
  }
}
let thrallSafe_request = ({state, world}: Fight.query) =>
  Thrall.requestThrallPositions(Input.positionWorld(world), state.thralls)
let thrallSafe_postRun = ({state, world, query}: Fight.query): decision<state> => {
  let next = {...state, thralls: []}
  switch Thrall.safeThrallDirection(center, Input.positionWorld(world), state.thralls, query) {
  | None => {state: next, diagnostic: InsufficientEvidence}
  | Some(direction) =>
    let {first, second} = state.wailing
    let group =
      first
      ->Null.toOption
      ->Option.orElse(second->Null.toOption)
      ->Option.mapOr("unknown", Fight.groupKey)
    let second = Option.isNone(first->Null.toOption) ? Null.null : second
    {
      state: {...next, wailing: {...state.wailing, first: Null.null, second}},
      alerts: [
        authoredAlert(
          "thrallPosition",
          ~options={durationMs: 6000.0, values: dict{"direction": direction, "group": group}},
        ),
      ],
    }
  }
}

let reisho_postRun = ({state}: context): decision<state> => {
  let num = state.reisho + 1
  let number = explicitAlert({
    messageKey: "number",
    durationMs: 1500.0,
    severity: Info,
    values: dict{"num": Numeric(Int.toFloat(num))},
  })
  let alerts =
    state.ghostTask->Null.toOption == Some(Fight.Tower) && num == 8
      ? [number, authoredAlert("tower", ~options={durationMs: 1500.0, severity: Alarm})]
      : [number]
  {state: {...state, reisho: num}, alerts}
}
let hauntingThrall_postRun = ({state, event, world}: context): decision<state> => {
  if (
    state.ghosts->Array.some(ghost => ghost.id == event.targetId) || state.ghosts->Array.length >= 2
  ) {
    {}
  } else {
    let ghosts = state.ghosts->Array.concat([{Fight.id: event.targetId, name: event.target}])
    if ghosts->Array.length < 2 {
      {state: {...state, ghosts}}
    } else {
      let task: Fight.ghostTask =
        ghosts->Array.some(ghost => world.player.matches(ghost.id)) ? Spread : Tower
      let partner = switch task {
      | Spread =>
        ghosts
        ->Array.find(ghost => !world.player.matches(ghost.id))
        ->Option.map(ghost => ghost.name)
      | Tower =>
        world.partyRoster()->Option.flatMap(roster =>
          roster.event.party
          ->Array.find(member =>
            member.inParty &&
            !world.player.matches(member.id) &&
            !(ghosts->Array.some(ghost => world.actor(Some(member.id)).matches(ghost.id)))
          )
          ->Option.flatMap(member => member.name->Null.toOption)
        )
      }
      {
        state: {...state, ghosts, ghostTask: Null.make(task)},
        alerts: [
          authoredAlert(
            "ghost." ++ Fight.ghostKey(task),
            ~options={values: dict{"player": partner->Option.getOr("???")}},
          ),
        ],
      }
    }
  }
}

let rules = (idFor: CriterionActions.idFor) => {
  let thrallSwipe: castMatch = {
    abilityId: Many([idFor("840B"), idFor("840C")]),
    source: "Devilish Thrall",
  }
  let unnaturalWail: castMatch = {abilityId: One(idFor("8417")), source: boss}
  let wailingSpread = idFor("8418")
  let wailingStack = idFor("8419")
  [
    bindAbility({
      id: "barreling-smash",
      eventKind: StartsUsing,
      match: {abilityId: One(idFor("8653")), source: "Shishu Raiko"},
      postRun: barrelingSmash_postRun,
    }),
    bindAbility({
      id: "yuki-auto",
      eventKind: ActionEffect,
      match: {abilityId: One("7A58"), source: yuki},
      updateState: yukiAuto_updateState,
    }),
    bindAbility({
      id: "yuki-swipes",
      eventKind: StartsUsing,
      match: {abilityId: Many([idFor("8685"), idFor("8686")]), source: yuki},
      postRun: yukiSwipes_postRun(idFor("8685")),
    }),
    bindAbility({
      id: "smokeater-count",
      eventKind: ActionEffect,
      match: {abilityId: Many([idFor("83F9"), idFor("83FA")]), source: boss},
      postRun: smokeaterCount_postRun(idFor("83F9")),
    }),
    bindCombatant({
      id: "noble-pursuit",
      eventKind: AddedCombatant,
      match: rairinMatch,
      postRun: noblePursuit_postRun,
    }),
    bindAbility({
      id: "wailing-round",
      eventKind: StartsUsing,
      match: unnaturalWail,
      updateState: wailingRound_updateState,
    }),
    bindAbility({
      id: "wailing-first-impact",
      eventKind: ActionEffect,
      match: unnaturalWail,
      condition: wailingFirstImpact_condition,
      updateState: wailingFirstImpact_updateState,
    }),
    bindEffect({
      id: "wailing-status",
      eventKind: GainsEffect,
      match: wailEffects,
      updateState: wailingStatus_updateState,
    }),
    bindEffect({
      id: "first-wailing",
      eventKind: GainsEffect,
      match: wailEffects,
      condition: firstWailing_condition,
      delayMs: Fixed(500.0),
      suppressMs: Fixed(1000.0),
      postRun: firstWailing_postRun,
    }),
    bindAbility({
      id: "vortex-of-the-thunder-eye",
      eventKind: StartsUsing,
      match: {abilityId: Many([idFor("8413"), idFor("8415")]), source: boss},
      postRun: vortexOfTheThunderEye_postRun(idFor("8415"), wailingSpread, wailingStack),
    }),
    bindAbility({
      id: "thunder-eye-followup",
      eventKind: ActionEffect,
      match: {abilityId: Many([wailingSpread, wailingStack]), source: boss},
      postRun: thunderEyeFollowup_postRun,
    }),
    bindAbility({
      id: "thrall-collect",
      eventKind: StartsUsing,
      match: thrallSwipe,
      updateState: thrallCollect_updateState,
    }),
    bindPositionCast({
      id: "thrall-safe",
      eventKind: StartsUsing,
      match: thrallSwipe,
      delayMs: Fixed(500.0),
      suppressMs: Fixed(1000.0),
      request: thrallSafe_request,
      postRun: thrallSafe_postRun,
    }),
    bindAbility({
      id: "reisho",
      eventKind: ActionEffect,
      match: {abilityId: One(idFor("840D"))},
      suppressMs: Fixed(500.0),
      postRun: reisho_postRun,
    }),
    bindMarker({
      id: "haunting-thrall",
      eventKind: HeadMarker,
      match: {markerId: One("01D8")},
      postRun: hauntingThrall_postRun,
    }),
  ]
}
