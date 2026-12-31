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
let nextChain = ({event, state, world}: captured<_>): option<darklitChain> =>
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
  | Some({swap: None}) => authoredAlert("darklitTowerNoSwap", ~options={...info, durationMs})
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
        authoredAlert("darklitTowerOtherSwap", ~options={...info, durationMs, values})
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
      Some(authoredAlert("baitCleave", ~options={...info, durationMs}))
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
        ? Some(authoredAlert("darklitStackOnYou", ~options={...info, durationMs}))
        : None
      let plan = detailed ? strategy(chains, groups, world) : None
      let towerStacks =
        groups.towerPlayers->Array.filter(player => stacks->Array.includes(player.id))
      switch (plan, towerStacks) {
      | (Some(plan), [towerStack]) =>
        let baitNorth = roleOf(world, baitStack.id) != Some("dps")
        if baitNorth != plan.north->Array.includes(towerStack.id) {
          self ? Some(authoredAlert("darklitStackNoSwap", ~options={...info, durationMs})) : None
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
type step = CheckStacks
type chainCapture = {message?: step}
type chainInput = captured<chainCapture>
type chainRule = {
  match: tetherMatch,
  condition: context => bool,
  postRun: chainInput => option<Mechanic.Timed.timed<Rules.decision, step>>,
}

let darklitChains = ({state, world, context, capture} as input: chainInput) => {
  let healerPlant = context.options.darklit == "healerPlantNW"
  let finish = (decision: Rules.decision, timers) => Some(
    Mechanic.Timed.withTimers(decision, timers),
  )
  switch capture.message {
  | None =>
    switch nextChain(input) {
    | None => None
    | Some(chain) =>
      let chains = [...state.darklit.chains, chain]
      let next = {...state, darklit: {...state.darklit, chains}}
      if chains->Array.length < 4 {
        finish({state: next}, [])
      } else {
        let alerts = initialAdvice(chains, world, healerPlant)->Option.mapOr([], alert => [alert])
        finish({state: next, alerts}, [After(2000.0, CheckStacks)])
      }
    }
  | Some(CheckStacks) if FruOraclePhase.current(state) != Some(Darklit) => None
  | Some(CheckStacks) =>
    stackAdvice(state.darklit, world, healerPlant)->Option.flatMap(alert =>
      finish(Rules.alerts([alert]), [])
    )
  }
}
let darklitHallowedWings_postRun = ({event}: context) =>
  announce(
    "darklitWingStacks",
    ~options={...info, values: dict{"dir": event.abilityId == "9D23" ? "E" : "W"}},
  )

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
    match: Rules.darkWater,
    condition: darklitDarkWater_condition,
    updateState: darklitDarkWater_updateState,
  }),
  bindEventGroup({
    id: "darklit-chains",
    events: {
      "Tether": (
        {
          match: {id: One("006E")},
          condition: darklitActive,
          postRun: darklitChains,
        }: chainRule
      ),
    },
  }),
  bindAbility({
    id: "darklit-spirit-taker",
    eventKind: StartsUsing,
    match: {source: oracle, abilityId: One("9D60")},
    condition: darklitActive,
    delayMs: Fixed(500.0),
    task: {cancelOn: endOracleMechanic},
    response: spread(~options={severity: Alert, durationMs: 2000.0}, ()),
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
