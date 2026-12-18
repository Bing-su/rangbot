open EncounterDefinition
open! TopState
module Rules = TopRules

let symbols: matchTable<symbol> = matchMarkers([
  ("01A0", Circle),
  ("01A1", Triangle),
  ("01A2", Square),
  ("01A3", Cross),
])
let eyes = matchLocations([
  ("01", "N"),
  ("02", "NE"),
  ("03", "E"),
  ("04", "SE"),
  ("05", "S"),
  ("06", "SW"),
  ("07", "W"),
  ("08", "NW"),
])
let glitchKey = (value: glitch) => (value :> string)
let symbolKey = (value: symbol) => (value :> string)
let update = (state: state, partySynergy) => {...state, partySynergy}
let glitchName = glitch => glitch->Null.toOption->Option.mapOr("unknown", glitchKey)
let synergyCloneKind = npc =>
  switch npc {
  | Some("3D62") => Some(Male)
  | Some("3D63") => Some(Female)
  | _ => None
  }
let glitchCollector_updateState = ({event, state}: context) => {
  let glitch: glitch = event.effectId == "D63" ? Mid : Remote
  update(state, {...state.partySynergy, glitch: Null.make(glitch)})
}
let synergyMarkerCollector_updateState = ({event, state} as context: context) =>
  switch symbols.get(markerId(context)) {
  | None => state
  | Some(symbol) =>
    let target: markedTarget = {id: event.targetId, name: event.target, symbol}
    let partners = Input.collect(state.partySynergy.partners, target.id, target)
    update(state, {...state.partySynergy, partners})
  }
let synergyClones_condition = ({state, event}: context) =>
  state.phase == P2 &&
    (synergyCloneKind(MemoryFields.memoryNpcId(asMemory(event)))->Option.isSome ||
      state.partySynergy.clones->Dict.has(event.id))
let synergyClones_updateState = ({event, state}: context) => {
  let current = state.partySynergy.clones
  let memory = asMemory(event)
  if event.change == "Remove" {
    update(state, {...state.partySynergy, clones: Input.remove(current, event.id)})
  } else {
    let previous = current->Dict.get(event.id)
    let kind =
      synergyCloneKind(MemoryFields.memoryNpcId(memory))->Option.orElse(
        previous->Option.map(clone => clone.kind),
      )
    switch kind {
    | None => state
    | Some(kind) =>
      let weapon = switch MemoryFields.memoryNumber(memory, "WeaponId") {
      | Some(weapon) => Null.make(weapon)
      | None => previous->Option.mapOr(Null.null, clone => clone.weapon)
      }
      let clones = Input.collect(current, event.id, {kind, weapon})
      update(state, {...state.partySynergy, clones})
    }
  }
}
let partySynergy_postRun = ({state}: context) => {
  let clones = state.partySynergy.clones->Dict.valuesToArray
  let (male, female) = clones->Array.partition(clone => clone.kind == Male)
  if (
    male->Array.length == 0 ||
    female->Array.length == 0 ||
    clones->Array.some(clone => clone.weapon->Null.toOption->Option.isNone)
  ) {
    Rules.diagnostic(PartySynergyWeapons)
  } else {
    let inside = clone => clone.weapon->Null.toOption == Some(4.0)
    let key = switch (male->Array.some(inside), female->Array.some(inside)) {
    | (true, true) => "superliminalStrength"
    | (true, false) => "blizzardStrength"
    | (false, true) => "superliminalBladework"
    | (false, false) => "blizzardBladework"
    }
    Rules.alert(key)
  }
}
let synergyPartner_postRun = ({state, world}: context) => {
  let {partners, glitch} = state.partySynergy
  let glitch = glitchName(glitch)
  let options = {...Rules.info, durationMs: 14000.0}
  let current = world.player.id->Option.flatMap(id => partners->Dict.get(id))
  switch current {
  | None => Rules.alerts([authoredAlert("glitch." ++ glitch, ~options)])
  | Some(current) =>
    let partner =
      partners
      ->Dict.valuesToArray
      ->Array.find(other => other.symbol == current.symbol && !world.player.matches(other.id))
    let values = dict{"glitch": glitch, "symbol": symbolKey(current.symbol)}
    let alert = switch partner {
    | None => authoredAlert("glitchMarkerUnknown", ~options={...options, values})
    | Some(partner) =>
      authoredAlert(
        "glitchMarkerPartner",
        ~options={...options, values: Input.collect(values, "player", partner.name)},
      )
    }
    Rules.alerts([alert])
  }
}
let opticalUnitLocation_postRun = ({event}: context): Rules.decision =>
  switch eyes.get(event.location) {
  | None => {}
  | Some(direction) =>
    Rules.alerts([
      authoredAlert(
        "eyeLocation",
        ~options={...Rules.info, durationMs: 4000.0, values: dict{"direction": direction}},
      ),
    ])
  }
let spotlight_condition = context => markerNumber(context) == 100.0
let spotlight_postRun = ({event, state, world}: context): Rules.decision => {
  let targets = state.partySynergy.stack->Array.concat([target(event)])
  let next = update(state, {...state.partySynergy, stack: targets})
  switch sortedTargets(targets) {
  | [first, second] =>
    let self = targets->Array.some(target => world.player.matches(target.id))
    let alerts = self ? [authoredAlert("global.stackOnYou")] : []
    let values = dict{
      "glitch": glitchName(state.partySynergy.glitch),
      "first": first.name,
      "second": second.name,
    }
    {
      state: next,
      alerts: alerts->Array.concat([
        authoredAlert("spotlightStacks", ~options={...Rules.info, values}),
      ]),
    }
  | _ => {state: next}
  }
}
let optimizedMeteor_condition = context => markerNumber(context) == 346.0 && isYou(context)
let beyondDefense_postRun = ({event, state, world}: context): Rules.decision =>
  if world.player.matches(event.targetId) {
    Rules.alerts([authoredAlert("dontStack", ~options={severity: Alarm})])
  } else if (
    world.player.id->Option.flatMap(id => state.dynamis.deltaTethers->Dict.get(id)) == Some(Green)
  ) {
    {}
  } else {
    Rules.infoAlert("global.stackMarker")
  }

let rules = [
  bindEffect({
    id: "glitch-collector",
    eventKind: GainsEffect,
    match: {effectId: Many(["D63", "D64"])},
    suppressMs: Fixed(10000.0),
    updateState: glitchCollector_updateState,
  }),
  bindMarkerObserver({
    id: "synergy-marker-collector",
    eventKind: HeadMarker,
    updateState: synergyMarkerCollector_updateState,
  }),
  bindMemoryObserver({
    id: "synergy-clones",
    eventKind: CombatantMemory,
    condition: synergyClones_condition,
    updateState: synergyClones_updateState,
  }),
  bindAbility({
    id: "party-synergy",
    eventKind: ActionEffect,
    match: {abilityId: One("7B3E"), source: omega},
    delayMs: Fixed(5500.0),
    guard: TopPhases.through(P2),
    suppressMs: Fixed(1000.0),
    postRun: partySynergy_postRun,
  }),
  bindEffect({
    id: "synergy-partner",
    eventKind: GainsEffect,
    match: {effectId: Many(["D63", "D64"])},
    delayMs: Fixed(500.0),
    guard: TopPhases.through(P2),
    suppressMs: Fixed(10000.0),
    postRun: synergyPartner_postRun,
  }),
  bindMapEffect({
    id: "optical-unit-location",
    eventKind: MapEffect,
    match: {location: Many(eyes.keys), flags: One("00020001")},
    delayMs: Fixed(5000.0),
    guard: TopPhases.through(P2),
    suppressMs: Fixed(99999000.0),
    postRun: opticalUnitLocation_postRun,
  }),
  bindMarkerObserver({
    id: "spotlight",
    eventKind: HeadMarker,
    condition: spotlight_condition,
    postRun: spotlight_postRun,
  }),
  bindMarkerObserver({
    id: "optimized-meteor",
    eventKind: HeadMarker,
    condition: optimizedMeteor_condition,
    alert: authoredAlert("meteorOnYou"),
  }),
  bindAbility({
    id: "beyond-defense",
    eventKind: ActionEffect,
    match: {abilityId: One("7B28")},
    postRun: beyondDefense_postRun,
  }),
  onCast("party-synergy-cosmo-memory", {abilityId: One("7B22"), source: omegaM}, aoe()),
]
