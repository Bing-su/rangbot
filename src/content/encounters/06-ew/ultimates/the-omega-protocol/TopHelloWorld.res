open EncounterDefinition
open! TopState
module Rules = TopRules

let update = (state: state, helloWorld) => {...state, helloWorld}
external colorKey: rotColor => string = "%identity"
let rotColor = (effectId): rotColor => effectId == "D65" ? Blue : Red
let insufficient: Rules.decision = {diagnostic: InsufficientEvidence}

let sniperFodderCollect_updateState = ({state, event}: context) => {
  let marking = event.effectId == "D61" ? Spread : Stack
  let cannonFodder = Input.collect(state.helloWorld.cannonFodder, event.targetId, marking)
  update(state, {...state.helloWorld, cannonFodder})
}
let rosterTargets = (world: Input.world) => {
  let roster = world.partyRoster()->Option.mapOr([], roster => roster.event.party)
  roster->Array.filterMap((member: Input.member) =>
    switch member.name->Null.toOption {
    | Some(name) if member.inParty && !world.player.matches(member.id) =>
      Some(({id: member.id, name}: target))
    | _ => None
    }
  )
}
let allMarked = fodder => {
  let (spreads, stacks) = fodder->Dict.valuesToArray->Array.partition(marking => marking == Spread)
  spreads->Array.length == 4 && stacks->Array.length == 2
}

let stackSniperFodder_postRun = ({state, world}: context): Rules.decision => {
  let fodder = state.helloWorld.cannonFodder
  let marking = world.player.id->Option.flatMap(id => fodder->Dict.get(id))
  let complete = allMarked(fodder)
  if world.player.id->Option.isNone || marking == Some(Spread) {
    {}
  } else if marking->Option.isNone && !complete {
    insufficient
  } else {
    let others = rosterTargets(world)
    let partner = others->Array.find(target => fodder->Dict.get(target.id) == marking)
    let opposite = marking == Some(Stack) ? None : Some(Stack)
    let opponents = complete
      ? others->Array.filter(target => fodder->Dict.get(target.id) == opposite)->sortedTargets
      : []
    let options = {durationMs: 15000.0}
    let stack = switch (opponents->Array.get(0), opponents->Array.get(1)) {
    | (Some(first), Some(second)) =>
      let key = marking == Some(Stack) ? "sniperStack" : "unmarkedSniperStack"
      authoredAlert(
        key,
        ~options={...options, values: dict{"first": first.name, "second": second.name}},
      )
    | _ => authoredAlert("global.stackMarker", ~options)
    }
    let alerts = switch partner {
    | None => [stack]
    | Some(partner) => [
        stack,
        authoredAlert(
          "sniperStackPartner",
          ~options={...options, severity: Info, values: dict{"player": partner.name}},
        ),
      ]
    }
    Rules.alerts(alerts)
  }
}

let codeSmell_updateState = ({state, event}: context) => {
  let hello = state.helloWorld
  if event.effectId == "D6D" {
    update(state, {...hello, defamationTargets: addUnique(hello.defamationTargets, event.targetId)})
  } else {
    let color: rotColor = event.effectId == "D6E" ? Red : Blue
    let smellRot = Input.collect(hello.smellRot, event.targetId, color)
    update(state, {...hello, smellRot})
  }
}
let defamationColor_postRun = ({state}: context): Rules.decision => {
  let hello = state.helloWorld
  let colors =
    hello.defamationTargets->Array.filterMap(id => hello.smellRot->Dict.get(id))->Set.fromArray
  let color = colors->Set.size == 1 ? colors->Set.values->Array.fromIterator->Array.get(0) : None
  let key = "defamation." ++ color->Option.mapOr("unknown", colorKey)
  {
    state: update(state, {...hello, defamationColor: color->Null.fromOption}),
    alerts: [authoredAlert(key, ~options=Rules.info)],
  }
}
let ownRot = (state: state, world: Input.world) =>
  world.player.id->Option.flatMap(id => state.helloWorld.bugRot->Dict.get(id))
let latentDefectTower_postRun = ({state, world}: context): Rules.decision =>
  switch (ownRot(state, world), state.helloWorld.defamationColor->Null.toOption) {
  | (None, _) => {}
  | (Some(_), None) => insufficient
  | (Some(color), Some(defamation)) =>
    let key = color == defamation ? "towerDefamation" : "towerStack"
    Rules.alerts([
      authoredAlert(key, ~options={...Rules.info, values: dict{"color": colorKey(color)}}),
    ])
  }
let rotCollector_updateState = ({state, event}: context) => {
  let bugRot = Input.collect(state.helloWorld.bugRot, event.targetId, rotColor(event.effectId))
  update(state, {...state.helloWorld, bugRot})
}
let removeRot = (state: state, id) =>
  update(state, {...state.helloWorld, bugRot: Input.remove(state.helloWorld.bugRot, id)})
let rotLoss_updateState = ({state, event}: context) =>
  if state.helloWorld.bugRot->Dict.get(event.targetId) == Some(rotColor(event.effectId)) {
    removeRot(state, event.targetId)
  } else {
    state
  }
let rotPassOrGet_condition = ({state}: context) => state.helloWorld.latentDefect < 3
let rotPassOrGet_postRun = ({state, world}: context): Rules.decision => {
  let hello = state.helloWorld
  let alert =
    ownRot(state, world)->Option.isSome
      ? authoredAlert("passRot", ~options=Rules.info)
      : authoredAlert("getRot")
  {
    state: update(state, {...hello, bugRot: dict{}, latentDefect: hello.latentDefect + 1}),
    alerts: [alert],
  }
}
let latentDefectTether_postRun = ({event, state}: context): Rules.decision =>
  switch state.helloWorld.defamationColor->Null.toOption {
  | None => {}
  | Some(defamation) =>
    let stack: rotColor = defamation == Red ? Blue : Red
    let (key, color) = if event.effectId == "D71" {
      ("farTowerTether", stack)
    } else if event.durationMs >= 80000.0 {
      ("finalTowerTether", stack)
    } else {
      ("nearTowerTether", defamation)
    }
    Rules.alerts([authoredAlert(key, ~options={values: dict{"color": colorKey(color)}})])
  }
let regressionCollector_updateState = ({event, state}: context) => {
  let kind: regression = event.effectId == "DC9" ? Local : Remote
  let tether = Input.collect(state.helloWorld.tether, event.targetId, kind)
  update(state, {...state.helloWorld, tether})
}
let regressionBreak_postRun = ({state, event}: context): Rules.decision => {
  let {brokenPatches, tether} = state.helloWorld
  let tetherType = tether->Dict.get(event.targetId)
  if (
    (mod(brokenPatches, 2) == 1 && tetherType == Some(Local)) ||
      (brokenPatches == 7 && tetherType == Some(Remote))
  ) {
    Rules.alert("breakTether")
  } else {
    {}
  }
}
let regressionCleanup_updateState = ({state, event}: context) =>
  update(
    state,
    {...state.helloWorld, tether: Input.remove(state.helloWorld.tether, event.targetId)},
  )
let regressionBreakCounter_updateState = ({state}: context) =>
  update(state, {...state.helloWorld, brokenPatches: state.helloWorld.brokenPatches + 1})
let regressionBreakCounter_delayMs = ({event}: context) => event.durationMs
let regressionBreakCounter_postRun = ({state}: context): Rules.decision =>
  state.helloWorld.brokenPatches == 8
    ? {state: update(state, {...state.helloWorld, brokenPatches: 0})}
    : {}
let rotExpirySpread_postRun = ({event, state}: context): Rules.decision => {
  state: removeRot(state, event.targetId),
  alerts: [authoredAlert("global.spread", ~options=Rules.info)],
}

let relativeTargets = (targets: array<target>, world: Input.world) =>
  targets->Array.filter(target => !world.player.matches(target.id))
let names = (first: target, second: target) => dict{"first": first.name, "second": second.name}
let monitorPlayers_postRun = ({event, world, state}: context): Rules.decision => {
  let monitors = uniqueTarget(state.helloWorld.monitors, target(event))
  if monitors->Array.length != 3 {
    {state: update(state, {...state.helloWorld, monitors})}
  } else {
    let next = update(state, {...state.helloWorld, monitors: []})
    if !(monitors->Array.some(target => world.player.matches(target.id))) {
      {state: next, alerts: [authoredAlert("unmarked", ~options=Rules.info)]}
    } else {
      let partners = sortedTargets(relativeTargets(monitors, world))
      switch (partners->Array.get(0), partners->Array.get(1)) {
      | (Some(first), Some(second)) => {
          state: next,
          alerts: [authoredAlert("monitorPartners", ~options={values: names(first, second)})],
        }
      | _ => {state: next}
      }
    }
  }
}
let waveCannonStackCollector_updateState = ({state, event}: context) => {
  let cannonStacks = uniqueTarget(state.helloWorld.cannonStacks, target(event))
  update(state, {...state.helloWorld, cannonStacks})
}
let waveCannonStacks_postRun = ({state, world}: context): Rules.decision => {
  let next = update(state, {...state.helloWorld, cannonStacks: []})
  switch sortedTargets(state.helloWorld.cannonStacks) {
  | [first, second] =>
    let alert = if world.player.matches(first.id) || world.player.matches(second.id) {
      let other = world.player.matches(first.id) ? second : first
      authoredAlert("waveStackSelf", ~options={values: dict{"player": other.name}})
    } else {
      authoredAlert("waveStacks", ~options={...Rules.info, values: names(first, second)})
    }
    {state: next, alerts: [alert]}
  | _ => {state: next}
  }
}

let rules = [
  bindEffect({
    id: "sniper-fodder-collect",
    eventKind: GainsEffect,
    match: {effectId: Many(["D61", "D62"])},
    updateState: sniperFodderCollect_updateState,
  }),
  bindEffect({
    id: "spread-sniper-fodder",
    eventKind: GainsEffect,
    match: {effectId: One("D61")},
    condition: isYou,
    alert: authoredAlert("global.spread", ~options={severity: Info, durationMs: 15000.0}),
  }),
  bindEffect({
    id: "stack-sniper-fodder",
    eventKind: GainsEffect,
    match: {effectId: One("D62")},
    delayMs: Fixed(500.0),
    suppressMs: Fixed(1000.0),
    postRun: stackSniperFodder_postRun,
  }),
  bindEffect({
    id: "code-smell",
    eventKind: GainsEffect,
    match: {effectId: Many(["D6D", "D6E", "D6F"])},
    updateState: codeSmell_updateState,
  }),
  bindEffect({
    id: "defamation-color",
    eventKind: GainsEffect,
    match: {effectId: One("D6D")},
    delayMs: Fixed(500.0),
    suppressMs: Fixed(1000.0),
    postRun: defamationColor_postRun,
  }),
  bindAbility({
    id: "latent-defect-tower",
    eventKind: StartsUsing,
    match: {abilityId: One("7B6F"), source: omega},
    postRun: latentDefectTower_postRun,
  }),
  bindEffect({
    id: "rot-collector",
    eventKind: GainsEffect,
    match: {effectId: Many(["D65", "DC6"])},
    updateState: rotCollector_updateState,
  }),
  bindEffect({
    id: "rot-loss",
    eventKind: LosesEffect,
    match: {effectId: Many(["D65", "DC6"])},
    updateState: rotLoss_updateState,
  }),
  bindAbility({
    id: "rot-pass-or-get",
    eventKind: ActionEffect,
    match: {abilityId: Many(["7B5F", "7B60"]), source: omega},
    condition: rotPassOrGet_condition,
    suppressMs: Fixed(1000.0),
    postRun: rotPassOrGet_postRun,
  }),
  bindEffect({
    id: "latent-defect-tether",
    eventKind: GainsEffect,
    match: {effectId: Many(["D71", "DAF"])},
    condition: isYou,
    delayMs: Computed(Rules.beforeExpiration(8750.0)),
    postRun: latentDefectTether_postRun,
  }),
  bindEffect({
    id: "regression-collector",
    eventKind: GainsEffect,
    match: {effectId: Many(["DC9", "DCA"])},
    updateState: regressionCollector_updateState,
  }),
  bindEffect({
    id: "regression-break",
    eventKind: GainsEffect,
    match: {effectId: Many(["DC9", "DCA"])},
    condition: isYou,
    delayMs: Computed(Rules.beforeExpiration(6000.0)),
    postRun: regressionBreak_postRun,
  }),
  bindEffect({
    id: "regression-cleanup",
    eventKind: LosesEffect,
    match: {effectId: Many(["DC9", "DCA"])},
    updateState: regressionCleanup_updateState,
  }),
  bindEffect({
    id: "regression-break-counter",
    eventKind: GainsEffect,
    match: {effectId: One("DBC")},
    suppressMs: Fixed(1000.0),
    updateState: regressionBreakCounter_updateState,
    delayMs: Computed(regressionBreakCounter_delayMs),
    postRun: regressionBreakCounter_postRun,
  }),
  bindEffect({
    id: "rot-expiry-spread",
    eventKind: GainsEffect,
    match: {effectId: Many(["D65", "DC6"])},
    condition: isYou,
    delayMs: Computed(Rules.beforeExpiration(3000.0)),
    postRun: rotExpirySpread_postRun,
  }),
  onCast("east-monitor", {abilityId: One("7B6B"), source: omega}, callout("eastMonitor")),
  onCast("west-monitor", {abilityId: One("7B6C"), source: omega}, callout("westMonitor")),
  bindEffect({
    id: "monitor-players",
    eventKind: GainsEffect,
    match: {effectId: Many(["D7C", "D7D"])},
    postRun: monitorPlayers_postRun,
  }),
  bindAbility({
    id: "wave-cannon-stack-collector",
    eventKind: ActionEffect,
    match: {abilityId: One("5779"), source: omega},
    updateState: waveCannonStackCollector_updateState,
  }),
  bindAbility({
    id: "wave-cannon-stacks",
    eventKind: ActionEffect,
    match: {abilityId: One("5779"), source: omega},
    delayMs: Fixed(300.0),
    suppressMs: Fixed(1000.0),
    postRun: waveCannonStacks_postRun,
  }),
]
