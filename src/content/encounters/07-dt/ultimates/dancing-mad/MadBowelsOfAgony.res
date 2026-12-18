open EncounterDefinition
open! MadState
module Rules = MadRules
module Crystal = MadCrystalPlan
open MadPhase

let isLocalInP3 = context => inP3(context) && isYou(context)
let isWindCrystal = ({event} as context: context) =>
  inP3(context) &&
  event.change == "Add" &&
  MemoryFields.memoryNpcId(memory(event)) == Some("1EC03C")
let update = (state: state, bowels: bowels) => {...state, bowels}
let debuffElement = (effectId): element => effectId == "640" ? Fire : Water
let castElement = (abilityId): element => abilityId == "BAF3" ? Fire : Water
let debuffWind = effectId => effectId == "642" ? Head : Tail

let heroDebuff_postRun = ({state, event}: context): Rules.decision => {
  let hero: hero = event.effectId == "1060" ? Chaos : Exdeath
  {
    state: update(state, {...state.bowels, hero: Null.make(hero)}),
    alerts: [authoredAlert("boaAttack." ++ heroKey(hero), ~options=Rules.info)],
  }
}
let boaElementCollect_updateState = ({state, event, world}: context) =>
  switch world.actor(Some(event.targetId)).id {
  | Some(id) if event.durationMs > 0.0 =>
    let element = debuffElement(event.effectId)
    let {players, durations} = state.bowels
    let key = elementKey(element)
    let duration = durations->Dict.get(key)->Option.getOr(event.durationMs)
    let players = Input.collect(players, id, {element, name: event.target})
    let durations = Input.collect(durations, key, duration)
    update(state, {...state.bowels, players, durations})
  | _ => state
  }
let boaWindCollect_updateState = ({state, event}: context) =>
  update(state, {...state.bowels, wind: Null.make(debuffWind(event.effectId))})
let boaDebuffPreview_postRun = ({state, event, world}: context) => {
  let wind = windKey(debuffWind(event.effectId))
  let (key, values) = switch (
    Crystal.shortElement(state.bowels),
    Crystal.elementOf(state.bowels, world),
  ) {
  | (None, _) => ("boaPersonalWind", dict{"wind": wind})
  | (Some(short), None) => ("boaShortWind", dict{"short": elementKey(short), "wind": wind})
  | (Some(short), Some(element)) => (
      "boaShortElementWind",
      dict{"short": elementKey(short), "element": elementKey(element), "wind": wind},
    )
  }
  Rules.alerts([authoredAlert(key, ~options={...Rules.info, durationMs: 14900.0, values})])
}
let boaCrystalPositions_condition = ({event} as context: context) =>
  inP3(context) && event.change == "Add"
let boaCrystalPositions_updateState = ({state, event}: context) => {
  let memory = memory(event)
  let crystal = switch MemoryFields.memoryNpcId(memory) {
  | Some("1EC03A") => Some("fire")
  | Some("1EC03B") => Some("water")
  | Some("1EC03C") => Some("wind")
  | _ => None
  }
  let bearing =
    MemoryFields.memoryPosition(memory)->Option.flatMap(({x, y}) =>
      Compass.bearingRadians(center, {x, y})
    )
  switch (crystal, bearing->Option.map(Input.direction8)) {
  | (Some(crystal), Some(direction)) if !isCardinal(direction) =>
    update(
      state,
      {...state.bowels, directions: Input.collect(state.bowels.directions, crystal, direction)},
    )
  | _ => state
  }
}
let boaCrystalPreview_postRun = ({state, context, world}: context) =>
  Rules.alerts([Crystal.crystalPreview(state.bowels, world, context.options.boa)])
let boaElementResolution_condition = ({event} as context: context) =>
  inP3(context) && event.durationMs > 0.0
let boaElementResolution_instance = (event: event) => event.effectId
let boaElementResolution_postRun = ({state, event, context, world}: context) =>
  Rules.alerts([
    Crystal.crystalResolution(
      state.bowels,
      world,
      context.options.boa,
      debuffElement(event.effectId),
    ),
  ])
let boaNextLongCrystal_condition = ({state, event} as context: context) =>
  inP3(context) &&
  !state.bowels.afterShockwave &&
  Crystal.shortElement(state.bowels) == Some(castElement(event.abilityId))
let boaNextLongCrystal_postRun = ({state, event}: context) => {
  let long = castElement(event.abilityId)->Crystal.otherElement->elementKey
  let values = dict{
    "long": long,
    "longDir": Crystal.direction(state.bowels, long),
    "windDir": Crystal.direction(state.bowels, "wind"),
  }
  Rules.alerts([
    authoredAlert("boaLongWindLater", ~options={...Rules.info, durationMs: 27000.0, values}),
  ])
}
let boaShockwaveComplete_updateState = ({state}: context) =>
  update(state, {...state.bowels, afterShockwave: true})
let boaNextWind_condition = ({state} as context: context) =>
  inP3(context) && state.bowels.afterShockwave
let boaNextWind_postRun = ({state, world, context}: context) => {
  let strategy = context.options.boa
  let dir =
    Crystal.windDestination(
      state.bowels.directions->Dict.get("wind"),
      world,
      strategy,
    )->Option.getOr("Unknown")
  let key = strategy == "lb3" ? "boaKnockbackLater" : "boaWindLater"
  Rules.alerts([authoredAlert(key, ~options={...Rules.info, values: dict{"dir": dir}})])
}
let boaWindResolved_updateState = ({state, event}: context) =>
  state.bowels.wind->Null.toOption == Some(debuffWind(event.effectId))
    ? update(state, {...state.bowels, wind: Null.null})
    : state
let p3ThunderRaidwide_postRun = ({event}: context) =>
  Rules.alerts([
    authoredAlert("thunderAwayFromExdeath", ~options={...Rules.info, durationMs: event.castTimeMs}),
  ])
let p3ThunderCleave_postRun = ({world}: context) => {
  let (key, severity) = switch world.player.role() {
  | Some("tank") => ("thunderCleaveSwap", Alert)
  | Some("healer") => ("thunderAvoidCleaves", Alert)
  | _ => ("thunderAvoidCleaves", Info)
  }
  Rules.alerts([authoredAlert(key, ~options={severity: severity})])
}
let p3ThunderSwap_condition = ({world, event}: context) =>
  world.player.isRole("tank") && world.actor(Some(event.targetId)).id->Option.isSome
let p3ThunderSwap_postRun = context =>
  Rules.alert(isYou(context) ? "thunderSwapAway" : "thunderSwapNear")
let p3Implosion_postRun = ({event}: context) =>
  Rules.infoAlert(event.abilityId == "BAFD" ? "implosionSidesFirst" : "implosionFrontBackFirst")
let vacuumWave_postRun = ({state, event, world, context}: context) => {
  let dir = Crystal.windDestination(
    state.bowels.directions->Dict.get("wind"),
    world,
    context.options.boa,
  )
  let vacuumFacing = state.bowels.wind->Null.toOption->Option.mapOr("none", windKey)
  let durationMs = event.castTimeMs +. 800.0
  let alert = switch dir {
  | None =>
    authoredAlert(
      "boaVacuumWithoutDirection",
      ~options={durationMs, values: dict{"vacuumFacing": vacuumFacing}},
    )
  | Some(dir) =>
    authoredAlert(
      "boaVacuumWave",
      ~options={durationMs, values: dict{"vacuumFacing": vacuumFacing, "dir": dir}},
    )
  }
  Rules.alerts([alert])
}
let vacuumWaveTankLimitBreak_condition = ({world, context}: context) =>
  world.player.isRole("tank") && context.options.boa == "lb3"

let rules = [
  bindEffect({
    id: "hero-debuff",
    eventKind: GainsEffect,
    match: {effectId: Many(["1060", "1062"])},
    condition: isLocalInP3,
    postRun: heroDebuff_postRun,
  }),
  onCast("bowels-of-agony", {source: chaos, abilityId: One("BAF2")}, aoe()),
  bindEffect({
    id: "boa-element-collect",
    eventKind: GainsEffect,
    match: {effectId: Many(["640", "641"])},
    condition: inP3,
    updateState: boaElementCollect_updateState,
  }),
  bindEffect({
    id: "boa-wind-collect",
    eventKind: GainsEffect,
    match: {effectId: Many(["642", "643"])},
    condition: isLocalInP3,
    updateState: boaWindCollect_updateState,
  }),
  bindEffect({
    id: "boa-debuff-preview",
    eventKind: GainsEffect,
    match: {effectId: Many(["642", "643"])},
    condition: isLocalInP3,
    delayMs: Fixed(100.0),
    task: {cancelOn: endKefkaPhase},
    postRun: boaDebuffPreview_postRun,
  }),
  bindMemoryObserver({
    id: "boa-crystal-positions",
    eventKind: CombatantMemory,
    condition: boaCrystalPositions_condition,
    updateState: boaCrystalPositions_updateState,
  }),
  Rules.observeMemory({
    id: "boa-crystal-preview",
    eventKind: CombatantMemory,
    condition: isWindCrystal,
    delayMs: Fixed(3000.0),
    suppressMs: Fixed(1000.0),
    task: {cancelOn: endKefkaPhase},
    postRun: boaCrystalPreview_postRun,
  }),
  Rules.instanceEffect({
    id: "boa-element-resolution",
    eventKind: GainsEffect,
    match: {effectId: Many(["640", "641"])},
    condition: boaElementResolution_condition,
    instance: boaElementResolution_instance,
    suppressMs: Fixed(1000.0),
    delayMs: Computed(Rules.beforeExpiration(4000.0)),
    task: {cancelOn: endKefkaPhase},
    postRun: boaElementResolution_postRun,
  }),
  bindAbility({
    id: "boa-next-long-crystal",
    eventKind: ActionEffect,
    match: {source: chaos, abilityId: Many(["BAF3", "BAF6"])},
    condition: boaNextLongCrystal_condition,
    suppressMs: Fixed(100000.0),
    postRun: boaNextLongCrystal_postRun,
  }),
  bindAbility({
    id: "boa-shockwave-complete",
    eventKind: ActionEffect,
    match: {source: chaos, abilityId: One("BAFF")},
    condition: inP3,
    updateState: boaShockwaveComplete_updateState,
  }),
  bindAbility({
    id: "boa-next-wind",
    eventKind: ActionEffect,
    match: {source: chaos, abilityId: Many(["BAF3", "BAF6"])},
    condition: boaNextWind_condition,
    suppressMs: Fixed(100000.0),
    postRun: boaNextWind_postRun,
  }),
  bindEffect({
    id: "boa-wind-resolved",
    eventKind: LosesEffect,
    match: {effectId: Many(["642", "643"])},
    condition: isLocalInP3,
    updateState: boaWindResolved_updateState,
  }),
  bindAbility({
    id: "p3-thunder-raidwide",
    eventKind: StartsUsing,
    match: {source: exdeath, abilityId: One("BB12")},
    postRun: p3ThunderRaidwide_postRun,
  }),
  bindAbility({
    id: "p3-thunder-cleave",
    eventKind: StartsUsing,
    match: {source: exdeath, abilityId: One("BB09")},
    postRun: p3ThunderCleave_postRun,
  }),
  bindAbility({
    id: "p3-thunder-swap",
    eventKind: ActionEffect,
    match: {source: exdeath, abilityId: One("BB09")},
    condition: p3ThunderSwap_condition,
    suppressMs: Fixed(4000.0),
    postRun: p3ThunderSwap_postRun,
  }),
  bindAbility({
    id: "p3-implosion",
    eventKind: StartsUsing,
    match: {source: chaos, abilityId: Many(["BAFD", "BAFE"])},
    postRun: p3Implosion_postRun,
  }),
  bindAbility({
    id: "vacuum-wave",
    eventKind: StartsUsing,
    match: {source: exdeath, abilityId: One("BB13")},
    postRun: vacuumWave_postRun,
  }),
  bindAbility({
    id: "vacuum-wave-tank-limit-break",
    eventKind: StartsUsing,
    match: {source: exdeath, abilityId: One("BB13")},
    condition: vacuumWaveTankLimitBreak_condition,
    delayMs: Computed(Rules.beforeCastEnds(2000.0)),
    task: {cancelOn: endKefkaPhase},
    alert: authoredAlert("tankLimitBreak", ~options={severity: Alarm}),
  }),
]
