open EncounterDefinition
open! TopState
module Rules = TopRules

let enterDynamis = (state: state, phase) => {
  let next = {...initialDynamis(), deltaTethers: state.dynamis.deltaTethers}
  if state.phase != Sigma || phase != Omega {
    next
  } else {
    // Omega clones may spawn before the phase transition, and later weapon updates omit their identity.
    {...next, clones: state.dynamis.clones, weapons: state.dynamis.weapons}
  }
}
let update = (state: state, dynamis: dynamis) => {...state, dynamis}
let pairs = (state: dynamis): clonePairs => {
  // Higher actor IDs attack first. Keep the slot of any clone whose weapon is still missing.
  let sorted =
    state.clones
    ->Dict.toArray
    ->Array.toSorted(((left, _), (right, _)) =>
      Float.compare(Input.parseInt(right, 16), Input.parseInt(left, 16))
    )
  let (males, females) = sorted->Array.partition(((_, clone)) => clone.kind == Male)
  let armed = actor =>
    switch actor {
    | Some((id, clone: clone)) =>
      switch (clone.position->Null.toOption, state.weapons->Dict.get(id)) {
      | (Some(position), Some(weapon)) =>
        Some(({kind: clone.kind, position, inside: weapon == 4.0}: armedClone))
      | _ => None
      }
    | _ => None
    }
  let pairAt = index =>
    switch (males->Array.get(index)->armed, females->Array.get(index)->armed) {
    | (Some(male), Some(female)) => Null.make({male, female})
    | _ => Null.null
    }
  (pairAt(0), pairAt(1))
}

let midDirection = ({x, y}: Compass.point, eastWest) =>
  switch (eastWest, x < 100.0, y < 100.0) {
  | (true, true, true) => "WSW"
  | (true, true, false) => "WNW"
  | (true, false, true) => "ESE"
  | (true, false, false) => "ENE"
  | (false, true, true) => "NNE"
  | (false, true, false) => "SSE"
  | (false, false, true) => "NNW"
  | (false, false, false) => "SSW"
  }
let axisDirection = ({x, y}: Compass.point, eastWest) =>
  eastWest ? x < 100.0 ? "W" : "E" : y < 100.0 ? "N" : "S"
let anchor = (pair: clonePair) =>
  !pair.male.inside && pair.female.inside ? pair.female.position : pair.male.position
let dodge = (pair: clonePair, eastWest, setting): dodge => {
  let direction = axisDirection(anchor(pair), eastWest)
  if pair.female.inside {
    {distance: "close", direction}
  } else if pair.male.inside {
    {distance: "mid", direction}
  } else if setting == "far" {
    {distance: "far", direction}
  } else {
    {distance: "mid", direction: midDirection(pair.female.position, eastWest)}
  }
}
let predictDodge = (first, second, eastWest, setting): dodgePair => {
  let rotationAnchor = (pair: clonePair) =>
    setting == "mid" && !pair.male.inside ? pair.female.position : anchor(pair)
  let a = axisDirection(rotationAnchor(first), eastWest)
  let b = axisDirection(rotationAnchor(second), !eastWest)
  let sameHalf = (a == "N" || a == "W") == (b == "N" || b == "W")
  {
    first: dodge(first, eastWest, setting),
    second: dodge(second, !eastWest, setting),
    rotation: sameHalf == eastWest ? "left" : "right",
  }
}

let tetherKey = (value: deltaTether) => (value :> string)
let trioKey = (value: trio) => (value :> string)
let deltaTethers_postRun = ({event, state, world}: context): Rules.decision => {
  let color: deltaTether = event.effectId == "D70" ? Green : Blue
  let deltaTethers = Input.collect(state.dynamis.deltaTethers, event.targetId, color)
  let alerts = world.player.matches(event.targetId)
    ? [authoredAlert("deltaTether." ++ tetherKey(color), ~options=Rules.info)]
    : []
  {state: update(state, {...state.dynamis, deltaTethers}), alerts}
}
let swivelCannon_postRun = ({event}: context) => {
  let key = event.abilityId == "7B95" ? "awayFromEye" : "towardsEye"
  Rules.alerts([authoredAlert(key, ~options={...Rules.info, durationMs: event.castTimeMs})])
}
let trioDebuffCollector_updateState = ({event, state}: context) => {
  let status: trio = event.effectId == "D72" ? Near : Distant
  let trio = Input.collect(state.dynamis.trio, event.targetId, status)
  update(state, {...state.dynamis, trio})
}
let deltaDebuffs_condition = ({state}: context) => state.phase == Delta
let deltaDebuffs_postRun = ({world, state}: context): Rules.decision =>
  switch world.player.id {
  | None => {}
  | Some(id) =>
    switch state.dynamis.trio->Dict.get(id) {
    | Some(debuff) =>
      Rules.alerts([authoredAlert("trio." ++ trioKey(debuff), ~options={durationMs: 8000.0})])
    | None if state.dynamis.deltaTethers->Dict.get(id) == Some(Blue) =>
      Rules.alerts([authoredAlert("unmarkedBlue", ~options={...Rules.info, durationMs: 8000.0})])
    | _ => {}
    }
  }

let sigmaLocation_request = ({event}: context) => Some(Rules.actorRequest([event.sourceId]))
let sigmaLocation_postRun = ({event, query}: context) => {
  let point =
    PositionQueryFields.positions(query)->Option.flatMap(positions =>
      positions->Array.find(sample => sample.actorId == event.sourceId)
    )
  let bearing =
    point->Option.flatMap(sample => Compass.bearingRadians(center, {x: sample.x, y: sample.y}))
  switch bearing {
  | None => Rules.diagnostic(SigmaPosition)
  | Some(bearing) =>
    let values = dict{"direction": Input.direction8(bearing)}
    Rules.alerts([authoredAlert("sigmaLocation", ~options={durationMs: 26000.0, values})])
  }
}
let inSigma = ({state}: context) => state.phase == Sigma
let sigmaDebuffs_postRun = ({state, world}: context) =>
  switch world.player.id->Option.flatMap(id => state.dynamis.trio->Dict.get(id)) {
  | None =>
    Rules.alerts([authoredAlert("noTrioDebuff", ~options={...Rules.info, durationMs: 5000.0})])
  | Some(debuff) =>
    Rules.alerts([authoredAlert("trio." ++ trioKey(debuff), ~options={durationMs: 16000.0})])
  }
let cloneMemory_condition = ({state}: context) => state.phase == Sigma || state.phase == Omega
let cloneMemory_updateState = ({state, event}: context) => {
  let dynamis = state.dynamis
  if event.change == "Remove" {
    update(
      state,
      {
        ...dynamis,
        clones: Input.remove(dynamis.clones, event.id),
        weapons: Input.remove(dynamis.weapons, event.id),
      },
    )
  } else {
    let memory = asMemory(event)
    let previous = dynamis.clones->Dict.get(event.id)
    let weapons = switch MemoryFields.memoryNumber(memory, "WeaponId") {
    | None => dynamis.weapons
    | Some(weapon) => Input.collect(dynamis.weapons, event.id, weapon)
    }
    let kind =
      cloneKind(MemoryFields.memoryNpcId(memory))->Option.orElse(
        previous->Option.map(clone => clone.kind),
      )
    let clones = switch kind {
    | None => dynamis.clones
    | Some(kind) =>
      let position = switch MemoryFields.memoryPosition(memory) {
      | Some({x, y}) => Null.make({Compass.x, y})
      | None => previous->Option.mapOr(Null.null, clone => clone.position)
      }
      Input.collect(dynamis.clones, event.id, {kind, position})
    }
    update(state, {...dynamis, weapons, clones})
  }
}
let sigmaSteelBlizzard_postRun = ({event, state}: context) =>
  switch state.dynamis.weapons->Dict.get(event.sourceId) {
  | None => Rules.diagnostic(SigmaWeapon)
  | Some(weapon) => Rules.alert(weapon == 4.0 ? "sigmaMoveIn" : "sigmaWait")
  }
let inOmega = ({state}: context) => state.phase == Omega
let omegaDebuffs_condition = context => inOmega(context) && isYou(context)
let omegaDebuffs_delayMs = ({event}: context) => event.durationMs > 40000.0 ? 35000.0 : 20000.0
let omegaDebuffs_postRun = ({event}: context) => {
  let key = event.effectId == "D72" ? "trio.near" : "trio.distant"
  Rules.alerts([authoredAlert(key, ~options={durationMs: 8000.0})])
}
let omegaTetherDetector_updateState = ({state}: context) =>
  update(state, {...state.dynamis, omegaTetherSeen: true})
let omegaTetherBait_condition = ({state} as context: context) =>
  inOmega(context) && !state.dynamis.omegaTetherSeen && isYou(context)

let omegaPreSafe_request = ({state}: context) => {
  let actorIds =
    state.dynamis.clones
    ->Dict.toArray
    ->Array.filterMap(((id, clone)) =>
      clone.position->Null.toOption->Option.isNone ? Some(id) : None
    )
  actorIds->Array.length == 0 ? None : Some(Rules.actorRequest(actorIds))
}
let omegaPreSafe_postRun = ({state, context, query}: context): Rules.decision => {
  let clones = state.dynamis.clones->Dict.copy
  PositionQueryFields.positions(query)->Option.forEach(positions =>
    positions->Array.forEach(sample =>
      clones
      ->Dict.get(sample.actorId)
      ->Option.forEach(
        clone => {
          let point: Compass.point = {x: sample.x, y: sample.y}
          clones->Dict.set(sample.actorId, {...clone, position: Null.make(point)})
        },
      )
    )
  )
  let dynamis = {...state.dynamis, clones}
  let (first, _) as clonePairs = pairs(dynamis)
  let next = update(state, {...dynamis, clonePairs: Null.make(clonePairs)})
  switch first->Null.toOption {
  | None => {state: next, diagnostic: Rules.check(OmegaClones)}
  | Some(pair) =>
    let preferMid =
      !pair.female.inside && !pair.male.inside && context.options.staffSwordDodge == "mid"
    let distance = if pair.female.inside {
      "close"
    } else if pair.male.inside {
      "inside"
    } else if preferMid {
      "mid"
    } else {
      "far"
    }
    let point = preferMid ? pair.female.position : anchor(pair)
    let select = preferMid ? midDirection : axisDirection
    let values = dict{
      "distance": distance,
      "northSouth": select(point, false),
      "eastWest": select(point, true),
    }
    {
      state: next,
      alerts: [authoredAlert("omegaPreSafe", ~options={...Rules.info, durationMs: 5500.0, values})],
    }
  }
}

let omegaSafeSpots_postRun = ({event, state, context}: context): Rules.decision => {
  let (first, second) = switch state.dynamis.clonePairs->Null.toOption {
  | None => pairs(state.dynamis)
  | Some(pairs) => pairs
  }
  switch (first->Null.toOption, second->Null.toOption) {
  | (Some(first), Some(second)) =>
    let spots = predictDodge(
      first,
      second,
      event.abilityId == "7B9B",
      context.options.staffSwordDodge,
    )
    let values = dict{
      "firstDistance": spots.first.distance,
      "firstDirection": spots.first.direction,
      "secondDistance": spots.second.distance,
      "secondDirection": spots.second.direction,
      "rotation": spots.rotation,
    }
    {
      state: update(state, {...state.dynamis, dodges: Null.make(spots)}),
      alerts: [authoredAlert("omegaSafe", ~options={durationMs: event.castTimeMs, values})],
    }
  | _ => Rules.diagnostic(OmegaClones)
  }
}
let omegaSafeSpotReminder_postRun = ({state}: context): Rules.decision =>
  switch state.dynamis.dodges->Null.toOption {
  | Some(spots) =>
    let values = dict{
      "distance": spots.second.distance,
      "direction": spots.second.direction,
      "rotation": spots.rotation,
    }
    Rules.alerts([authoredAlert("omegaSafeReminder", ~options={values: values})])
  | None => {}
  }

let rules = [
  bindEffect({
    id: "delta-tethers",
    eventKind: GainsEffect,
    match: {effectId: Many(["D70", "DB0"])},
    postRun: deltaTethers_postRun,
  }),
  bindAbility({
    id: "swivel-cannon",
    eventKind: StartsUsing,
    match: {abilityId: Many(["7B94", "7B95"]), source: omega},
    postRun: swivelCannon_postRun,
  }),
  bindEffect({
    id: "trio-debuff-collector",
    eventKind: GainsEffect,
    match: {effectId: Many(["D72", "D73"])},
    updateState: trioDebuffCollector_updateState,
  }),
  bindAbility({
    id: "delta-debuffs",
    eventKind: ActionEffect,
    match: {abilityId: One("7B6D")},
    condition: deltaDebuffs_condition,
    suppressMs: Fixed(5000.0),
    postRun: deltaDebuffs_postRun,
  }),
  bindPositionCast({
    id: "sigma-location",
    eventKind: ActionEffect,
    match: {abilityId: One("8014"), source: omegaM},
    delayMs: Fixed(5400.0),
    suppressMs: Fixed(1000.0),
    request: sigmaLocation_request,
    postRun: sigmaLocation_postRun,
  }),
  bindAbility({
    id: "sigma-debuffs",
    eventKind: ActionEffect,
    match: {abilityId: One("7B04")},
    condition: inSigma,
    suppressMs: Fixed(5000.0),
    postRun: sigmaDebuffs_postRun,
  }),
  bindMemoryObserver({
    id: "clone-memory",
    eventKind: CombatantMemory,
    condition: cloneMemory_condition,
    updateState: cloneMemory_updateState,
  }),
  bindAbility({
    id: "sigma-steel-blizzard",
    eventKind: ActionEffect,
    match: {abilityId: One("7B2E"), source: omegaM},
    condition: inSigma,
    delayMs: Fixed(8000.0),
    suppressMs: Fixed(1000.0),
    postRun: sigmaSteelBlizzard_postRun,
  }),
  bindEffect({
    id: "omega-debuffs",
    eventKind: GainsEffect,
    match: {effectId: Many(["D72", "D73"])},
    condition: omegaDebuffs_condition,
    delayMs: Computed(omegaDebuffs_delayMs),
    postRun: omegaDebuffs_postRun,
  }),
  bindTether({
    id: "omega-tether-detector",
    eventKind: Tether,
    match: {id: One("0059")},
    condition: inOmega,
    suppressMs: Fixed(30000.0),
    updateState: omegaTetherDetector_updateState,
  }),
  bindCountedEffect({
    id: "omega-tether-bait",
    eventKind: GainsEffect,
    match: {effectId: One("D74"), count: One("03")},
    condition: omegaTetherBait_condition,
    alert: authoredAlert("baitTethers", ~options={severity: Alarm, durationMs: 8000.0}),
  }),
  bindPositionCast({
    id: "omega-pre-safe",
    eventKind: ActionEffect,
    match: {abilityId: One("8015"), source: omegaM},
    delayMs: Fixed(4000.0),
    suppressMs: Fixed(1000.0),
    request: omegaPreSafe_request,
    postRun: omegaPreSafe_postRun,
  }),
  bindAbility({
    id: "omega-safe-spots",
    eventKind: StartsUsing,
    match: {abilityId: Many(["7B9B", "7B9C"]), source: omega},
    postRun: omegaSafeSpots_postRun,
  }),
  bindAbility({
    id: "omega-safe-spot-reminder",
    eventKind: StartsUsing,
    match: {abilityId: Many(["7B9B", "7B9C"]), source: omega},
    delayMs: Computed(Rules.castTime),
    postRun: omegaSafeSpotReminder_postRun,
  }),
]
