open EncounterDefinition
module Fight = AthenaSavageState
type state = Fight.state
type context = Fight.context
let tiltEffects = ["DF8", "DF9"]
let shortRole = role => role == "shortLight" || role == "shortDark"
let roleFor = (genesis: Fight.genesis, player) =>
  genesis.assignments->Dict.get(player)->Option.map(assignment => assignment.role)
let inGenesis = ({state}: context) => Fight.inPhase(state, "pangenesis")
let assigning = (context: context) => inGenesis(context) && !context.state.genesis.called
let personalGenesis = context => inGenesis(context) && Fight.personal(context)

let initialAssignment = (genesis: Fight.genesis, playerId, strategy) =>
  switch roleFor(genesis, playerId) {
  | None => []
  | Some(role) if role == "not" || role == "one" =>
    let partner =
      genesis.assignments
      ->Dict.toArray
      ->Array.find(((id, value)) => id != playerId && value.role == role)
    let player = partner->Option.mapOr("???", ((_, entry)) => entry.name)
    if strategy == "agnostic" {
      [
        authoredAlert(
          "genesis" ++ role,
          ~options={durationMs: 12000.0, values: dict{"player": player}},
        ),
      ]
    } else {
      let first = role == strategy
      let tower = first ? "firstTower" : strategy == "not" ? "secondTowerMerge" : "secondTower"
      [
        authoredAlert(
          "genesis" ++ role ++ "Tower",
          ~options={
            durationMs: first ? 12000.0 : 17000.0,
            values: dict{"player": player, "tower": tower},
          },
        ),
      ]
    }
  | Some(role) =>
    let long = role == "longLight" || role == "longDark"
    let key = long && strategy == "not" ? role ++ "Merge" : role
    [authoredAlert(key, ~options={durationMs: long ? 17000.0 : 12000.0})]
  }

let nextTower = (genesis: Fight.genesis, playerId, strategy) =>
  switch (
    genesis.lastTower->Null.toOption,
    roleFor(genesis, playerId),
    genesis.tilt->Null.toOption,
  ) {
  | (Some(lastTower), Some(role), Some(tilt)) =>
    let switchKey = lastTower == "light" ? "darkTowerSwitch" : "lightTowerSwitch"
    if genesis.towers == 1 && strategy == "not" {
      role == "not" || shortRole(role) ? [authoredAlert(switchKey, ~options={severity: Info})] : []
    } else if tilt == lastTower {
      [authoredAlert(switchKey)]
    } else {
      let shouldRemind =
        strategy != "agnostic" && (genesis.towers != 1 || role == "one" || shortRole(role))
      let key = lastTower == "light" ? "lightTower" : "darkTower"
      shouldRemind ? [authoredAlert(key, ~options={severity: Info})] : []
    }
  | _ => []
  }

let roleFromEffect = (event: Fight.event, prior) =>
  switch event.effectId {
  | "DF8" => Some(event.durationMs > 18000.0 ? "longLight" : "shortLight")
  | "DF9" => Some(event.durationMs > 18000.0 ? "longDark" : "shortDark")
  | "E09" => Fight.parseInt(event.count, 16) == 1.0 ? Some("one") : prior
  | "E22" => Some(prior->Option.getOr("not"))
  | _ => prior
  }

let rememberAssignment = ({state, event, world}: context) =>
  switch world.actor(Some(event.targetId)).id {
  | Some(id) =>
    let genesis = state.genesis
    switch roleFromEffect(event, roleFor(genesis, id)) {
    | Some(role) =>
      let assignments = Dict.copy(genesis.assignments)
      assignments->Dict.set(id, {role, name: event.target})
      {...state, genesis: {...genesis, assignments}}
    | None => state
    }
  | None => state
  }

let warnInitial = ({state, world, context}: context): decision<state> =>
  switch world.player.id {
  | Some(id) => {
      state: {...state, genesis: {...state.genesis, called: true}},
      alerts: initialAssignment(state.genesis, id, context.options.pangenesisFirstTower),
    }
  | None => {}
  }

let tilt = (event: Fight.event) => event.effectId == "DF8" ? "light" : "dark"
let gainTilt = ({state, event}: context) => {
  ...state,
  genesis: {...state.genesis, tilt: Null.make(tilt(event))},
}
let loseTilt = ({state, event}: context) =>
  state.genesis.tilt->Null.toOption == Some(tilt(event))
    ? {...state, genesis: {...state.genesis, tilt: Null.null}}
    : state
let rememberTower = ({state, event}: context) => {
  ...state,
  genesis: {...state.genesis, lastTower: Null.make(event.abilityId == "8343" ? "light" : "dark")},
}

let warnSlimes = ({state, world}: context): decision<state> => {
  let towers = state.genesis.towers + 1
  let role = world.player.id->Option.flatMap(id => roleFor(state.genesis, id))
  {
    state: {...state, genesis: {...state.genesis, towers}},
    alerts: towers == 3 && role == Some("not")
      ? [authoredAlert("slimeTethers", ~options={severity: Alarm})]
      : [],
  }
}

let nextAvailable = (context: context) =>
  inGenesis(context) &&
  context.state.genesis.lastTower->Null.toOption->Option.isSome &&
  context.state.genesis.towers < 3

let warnNextTower = ({state, world, context}: context): decision<state> => {
  alerts: world.player.id->Option.mapOr([], id =>
    nextTower(state.genesis, id, context.options.pangenesisFirstTower)
  ),
}

let rules = [
  bindEffect({
    id: "pangenesis-assignments",
    eventKind: GainsEffect,
    match: {effectId: Many(["E22", "E09"]->Array.concat(tiltEffects))},
    condition: assigning,
    updateState: rememberAssignment,
  }),
  bindEffect({
    id: "pangenesis-initial",
    eventKind: GainsEffect,
    match: {effectId: One("E22")},
    condition: assigning,
    delayMs: Fixed(500.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("pallas-phase")}},
    postRun: warnInitial,
  }),
  bindEffect({
    id: "pangenesis-tilt-gain",
    eventKind: GainsEffect,
    match: {effectId: Many(["DF8", "DF9"])},
    condition: personalGenesis,
    updateState: gainTilt,
  }),
  bindEffect({
    id: "pangenesis-tilt-lose",
    eventKind: LosesEffect,
    match: {effectId: Many(["DF8", "DF9"])},
    condition: personalGenesis,
    updateState: loseTilt,
  }),
  bindAbility({
    id: "pangenesis-last-tower",
    eventKind: ActionEffect,
    match: {abilityId: Many(["8343", "8344"])},
    condition: personalGenesis,
    updateState: rememberTower,
  }),
  bindAbility({
    id: "pangenesis-tower-round",
    eventKind: ActionEffect,
    match: {abilityId: One("8343")},
    condition: inGenesis,
    suppressMs: Fixed(3000.0),
    postRun: warnSlimes,
  }),
  bindEffect({
    id: "pangenesis-next-tower",
    eventKind: GainsEffect,
    match: {effectId: One("DF8")},
    condition: nextAvailable,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(3000.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("pallas-phase")}},
    postRun: warnNextTower,
  }),
]
