open EncounterDefinition
open! FruState
module Rules = FruRules

let endOracleMechanic = FruOraclePhase.endOracleMechanic
let darklitActive = ({state}: context) => FruOraclePhase.current(state) == Some(Darklit)
let adjacent = (chains: array<darklitChain>, first, second) =>
  chains->Array.some(((a, b)) =>
    (a.id == first && b.id == second) || (a.id == second && b.id == first)
  )
let nullableName = name => name == "" ? Null.null : Null.make(name)
let nextChain = ({event, state, world}: context): option<darklitChain> =>
  switch (world.actor(Some(event.sourceId)).id, world.actor(Some(event.targetId)).id) {
  | (Some(first), Some(second))
    if first != second &&
    state.darklit.chains->Array.length < 4 &&
    !adjacent(state.darklit.chains, first, second) =>
    Some((
      {id: first, name: nullableName(event.source)},
      {id: second, name: nullableName(event.target)},
    ))
  | _ => None
  }

type groups = {towerPlayers: array<partyActor>, baitPlayers: array<partyActor>}
let groupsFromChains = (chains: array<darklitChain>, world): option<groups> => {
  let towerPlayers =
    chains
    ->Array.flatMap(((a, b)) => [(a.id, a), (b.id, b)])
    ->Map.fromArray
    ->Map.values
    ->Array.fromIterator
  // Four undirected edges with four degree-two vertices establish the cycle.
  let valid =
    towerPlayers->Array.length == 4 &&
      towerPlayers->Array.every(player =>
        chains
        ->Array.filter(((first, second)) => first.id == player.id || second.id == player.id)
        ->Array.length == 2
      )
  if !valid {
    None
  } else {
    let tower = id => towerPlayers->Array.some(player => player.id == id)
    switch futuresParty(world) {
    | Some(party)
      if towerPlayers->Array.every(player => party->Array.some(member => member.id == player.id)) =>
      Some({towerPlayers, baitPlayers: party->Array.filter(player => !tower(player.id))})
    | _ => None
    }
  }
}
let roleOf = (world: world, id) =>
  world.player.matches(id) ? world.player.role() : world.actor(Some(id)).role()
type roles = {tank: partyActor, healer: partyActor, damage: array<partyActor>}
let roles = (players: array<partyActor>, world): option<roles> => {
  let group = role => players->Array.filter(({id}) => roleOf(world, id) == Some(role))
  switch (group("tank"), group("healer"), group("dps")) {
  | ([tank], [healer], [_, _] as damage) => Some({tank, healer, damage})
  | _ => None
  }
}
type swap = {tank: partyActor, damage: partyActor}
type plan = {north: array<string>, swap: option<swap>, bait: roles}
let strategy = (chains, groups: groups, world): option<plan> =>
  switch (roles(groups.towerPlayers, world), roles(groups.baitPlayers, world)) {
  | (Some({tank, healer, damage}), Some(bait)) =>
    let bowtie =
      damage->Array.every(player =>
        adjacent(chains, player.id, tank.id) && adjacent(chains, player.id, healer.id)
      )
    if bowtie {
      Some({north: [tank.id, healer.id], swap: None, bait})
    } else {
      switch damage->Array.filter(({id}) => adjacent(chains, id, tank.id)) {
      | [swap] => Some({north: [healer.id, swap.id], swap: Some({tank, damage: swap}), bait})
      | _ => None
      }
    }
  | _ => None
  }

let towerAdvice = (plan: option<plan>, world: world, durationMs) =>
  switch plan {
  | None => authoredAlert("darklitTower", ~options={durationMs: durationMs})
  | Some({swap: None}) => authoredAlert("darklitTowerNoSwap", ~options={...Rules.info, durationMs})
  | Some({swap: Some({tank, damage})}) =>
    switch (tank.name->Null.toOption, damage.name->Null.toOption) {
    | (Some(tankName), Some(damageName)) =>
      let partner = if world.player.matches(tank.id) {
        Some(damageName)
      } else if world.player.matches(damage.id) {
        Some(tankName)
      } else {
        None
      }
      switch partner {
      | None =>
        let values = dict{"first": damageName, "second": tankName}
        authoredAlert("darklitTowerOtherSwap", ~options={...Rules.info, durationMs, values})
      | Some(partner) =>
        authoredAlert("darklitTowerSwap", ~options={durationMs, values: dict{"partner": partner}})
      }
    | _ => authoredAlert("darklitTower", ~options={durationMs: durationMs})
    }
  }
let inGroup = (players: array<partyActor>, world: world) =>
  players->Array.some(player => world.player.matches(player.id))
let initialAdvice = (chains: array<darklitChain>, world: world, detailed) => {
  let groups = groupsFromChains(chains, world)
  let plan = detailed ? groups->Option.flatMap(groups => strategy(chains, groups, world)) : None
  let durationMs = 9000.0
  if (
    chains->Array.some(((first, second)) =>
      world.player.matches(first.id) || world.player.matches(second.id)
    )
  ) {
    Some(towerAdvice(plan, world, durationMs))
  } else {
    switch (groups, plan, world.player.role()) {
    | (Some(groups), _, _) if !inGroup(groups.baitPlayers, world) => None
    | (None, _, _) => None
    | (Some(_), None, _) => Some(authoredAlert("baitCleave", ~options={durationMs: durationMs}))
    | (Some(_), Some(_), Some("tank" | "healer")) =>
      Some(authoredAlert("baitCleave", ~options={...Rules.info, durationMs}))
    | (Some(_), Some(plan), _) =>
      let other =
        plan.bait.damage
        ->Array.find(player => !world.player.matches(player.id))
        ->Option.flatMap(player => player.name->Null.toOption)
      switch other {
      | None => Some(authoredAlert("baitCleave", ~options={durationMs: durationMs}))
      | Some(partner) =>
        Some(
          authoredAlert(
            "darklitBaitPartner",
            ~options={durationMs, values: dict{"partner": partner}},
          ),
        )
      }
    }
  }
}

let stackSwap = ({id, name}: partyActor, world: world, durationMs) =>
  switch (roleOf(world, id), world.player.role()) {
  | (Some(stackRole), Some(myRole)) =>
    let swapRole = switch stackRole {
    | "tank" => "melee"
    | "healer" => "ranged"
    | _ => "support"
    }
    if world.player.matches(id) {
      Some(
        authoredAlert(
          "darklitStackYouSwap",
          ~options={durationMs, values: dict{"swapRole": swapRole}},
        ),
      )
    } else {
      switch name->Null.toOption {
      | Some(player) if (stackRole == "dps") != (myRole == "dps") =>
        Some(
          authoredAlert(
            "darklitStackOtherSwap",
            ~options={durationMs, values: dict{"player": player, "swapRole": swapRole}},
          ),
        )
      | _ => None
      }
    }
  | _ => None
  }
let stackAdvice = ({chains, stacks}: darklit, world: world, detailed) =>
  switch groupsFromChains(chains, world) {
  | Some(groups) if inGroup(groups.baitPlayers, world) =>
    switch groups.baitPlayers->Array.filter(player => stacks->Array.includes(player.id)) {
    | [baitStack] =>
      let durationMs = 7000.0
      let self = world.player.matches(baitStack.id)
      let generic = self
        ? Some(authoredAlert("darklitStackOnYou", ~options={...Rules.info, durationMs}))
        : None
      let plan = detailed ? strategy(chains, groups, world) : None
      let towerStacks =
        groups.towerPlayers->Array.filter(player => stacks->Array.includes(player.id))
      switch (plan, towerStacks) {
      | (Some(plan), [towerStack]) =>
        let baitNorth = roleOf(world, baitStack.id) != Some("dps")
        if baitNorth != plan.north->Array.includes(towerStack.id) {
          self
            ? Some(authoredAlert("darklitStackNoSwap", ~options={...Rules.info, durationMs}))
            : None
        } else {
          stackSwap(baitStack, world, durationMs)->Option.orElse(generic)
        }
      | _ => generic
      }
    | _ => None
    }
  | _ => None
  }

let darklitDarkWater_condition = ({event, state} as context: context) =>
  darklitActive(context) && !(state.darklit.stacks->Array.includes(event.targetId))
let darklitDarkWater_updateState = ({state, event}: context) => {
  ...state,
  darklit: {...state.darklit, stacks: state.darklit.stacks->Array.concat([event.targetId])},
}
let darklitStackSwaps_condition = (context: context) =>
  darklitActive(context) &&
  context.state.darklit.chains->Array.length == 3 &&
  nextChain(context)->Option.isSome
let darklitStackSwaps_postRun = ({state, world, context}: context) =>
  stackAdvice(state.darklit, world, context.options.darklit == "healerPlantNW")->Option.map(alert =>
    Rules.alerts([alert])
  )
let darklitChains_postRun = ({state, world, context} as input: context): option<Rules.decision> =>
  switch nextChain(input) {
  | None => None
  | Some(chain) =>
    let chains = state.darklit.chains->Array.concat([chain])
    let next = {...state, darklit: {...state.darklit, chains}}
    let advice =
      chains->Array.length == 4
        ? initialAdvice(chains, world, context.options.darklit == "healerPlantNW")
        : None
    switch advice {
    | Some(alert) => Some({state: next, alerts: [alert]})
    | None => Some({state: next})
    }
  }
let darklitHallowedWings_postRun = ({event}: context) =>
  Rules.alerts([
    authoredAlert(
      "darklitWingStacks",
      ~options={...Rules.info, values: dict{"dir": event.abilityId == "9D23" ? "E" : "W"}},
    ),
  ])

let rules = [
  bindEffect({
    id: "akh-rhai-move",
    eventKind: GainsEffect,
    match: {effectId: One("8E1")},
    condition: darklitActive,
    suppressMs: Fixed(1000.0),
    delayMs: Fixed(4700.0),
    task: {cancelOn: endOracleMechanic},
    alert: authoredAlert("moveAway"),
  }),
  onCast("darklit-dragonsong", {source: oracle, abilityId: One("9D6D")}, bigAoe()),
  bindEffect({
    id: "darklit-dark-water",
    eventKind: GainsEffect,
    match: {effectId: One("99D")},
    condition: darklitDarkWater_condition,
    updateState: darklitDarkWater_updateState,
  }),
  Rules.tetherDecision({
    id: "darklit-stack-swaps",
    eventKind: Tether,
    match: {id: One("006E")},
    condition: darklitStackSwaps_condition,
    delayMs: Fixed(2000.0),
    task: {cancelOn: endOracleMechanic},
    postRun: darklitStackSwaps_postRun,
  }),
  Rules.tetherDecision({
    id: "darklit-chains",
    eventKind: Tether,
    match: {id: One("006E")},
    condition: darklitActive,
    postRun: darklitChains_postRun,
  }),
  bindAbility({
    id: "darklit-spirit-taker",
    eventKind: StartsUsing,
    match: {source: oracle, abilityId: One("9D60")},
    condition: darklitActive,
    delayMs: Fixed(500.0),
    task: {cancelOn: endOracleMechanic},
    response: spread(~options={durationMs: 2000.0}, ()),
  }),
  bindAbility({
    id: "darklit-hallowed-wings",
    eventKind: StartsUsing,
    match: {source: frost, abilityId: Many(["9D23", "9D24"])},
    condition: darklitActive,
    delayMs: Fixed(1000.0),
    task: {cancelOn: endOracleMechanic},
    postRun: darklitHallowedWings_postRun,
  }),
]
