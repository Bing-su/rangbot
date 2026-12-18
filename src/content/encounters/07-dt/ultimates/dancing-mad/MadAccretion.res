open EncounterDefinition
open! MadState
module Rules = MadRules
open MadPhase

let lines = matchEffects([("BBC", 1), ("BBD", 2), ("BBE", 3)])
type target = {id: string, name: string}
type actorRoles = {isRole: string => bool}
external actorRoles: Input.actor => actorRoles = "%identity"
let targetsByPriority = (accretion: accretion, world: Input.world, order) => {
  let first = []
  let second = []
  accretion.active
  ->Dict.toArray
  ->Array.forEach(((id, name)) => {
    let actor = actorRoles(world.actor(Some(id)))
    let line = accretion.lines->Dict.get(id)->Option.map(line => line.number)
    if order == "line" ? line == Some(1) : actor.isRole("healer") {
      first->Array.push({id, name})->ignore
    } else if order == "line" ? line == Some(2) : actor.isRole("dps") {
      second->Array.push({id, name})->ignore
    }
  })
  let unique = targets =>
    switch targets {
    | [target] => Some(target)
    | _ => None
    }
  (unique(first), unique(second))
}

let linePreview = (accretion: accretion, world: Input.world, order) =>
  switch playerEntry(world, accretion.lines) {
  | None => None
  | Some(own) =>
    let options = {...Rules.info, durationMs: 5000.0}
    let number = Rules.numeric(own.number)
    let priorities = world.player.isRole("healer")
      ? targetsByPriority(accretion, world, order)
      : (None, None)
    let alert = switch priorities {
    | (Some(first), Some(second)) if first.name != "" && second.name != "" =>
      let self = if world.player.matches(first.id) {
        "first"
      } else if world.player.matches(second.id) {
        "second"
      } else {
        "neither"
      }
      withValues(
        authoredAlert("accretionHealingOrder", ~options),
        dict{
          "number": number,
          "first": Text(first.name),
          "second": Text(second.name),
          "self": Text(self),
        },
      )
    | _ =>
      let partners =
        accretion.lines
        ->Dict.toArray
        ->Array.filterMap(((id, line)) =>
          !world.player.matches(id) && line.number == own.number && line.name != ""
            ? Some(line.name)
            : None
        )
      let (key, values) =
        partners->Array.length == 0
          ? ("accretionLine", dict{"number": number})
          : (
              "accretionLinePartners",
              dict{"number": number, "players": Text(partners->Array.join(", "))},
            )
      withValues(authoredAlert(key, ~options), values)
    }
    Some(alert)
  }

let nextHeal = (accretion: accretion, world: Input.world, order) => {
  let active = accretion.active->Dict.toArray
  let severity = world.player.isRole("healer") ? Alert : Info
  let heal = (id, name) =>
    world.player.matches(id)
      ? authoredAlert("accretionHealYou", ~options={severity: severity})
      : authoredAlert("accretionHealTarget", ~options={severity, values: dict{"player": name}})
  switch active {
  | [] => None
  | [(id, name)] if world.player.matches(id) || name != "" => Some(heal(id, name))
  | _ =>
    switch targetsByPriority(accretion, world, order) {
    | (Some(first), Some(_)) if first.name != "" => Some(heal(first.id, first.name))
    | _ => Some(authoredAlert("accretionCheckTarget", ~options={severity: severity}))
    }
  }
}
let accretionInLine_updateState = ({state, event, world}: context) =>
  switch (world.actor(Some(event.targetId)).id, lines.get(event.effectId)) {
  | (Some(id), Some(number)) =>
    let lines = Input.collect(state.accretion.lines, id, {number, name: event.target})
    {...state, accretion: {...state.accretion, lines}}
  | _ => state
  }
let accretionTargets_updateState = ({state, event, world}: context) =>
  switch world.actor(Some(event.targetId)).id {
  | None => state
  | Some(id) =>
    let active = Input.collect(state.accretion.active, id, event.target)
    let observedTargets = addUnique(state.accretion.observedTargets, id)
    {...state, accretion: {...state.accretion, active, observedTargets}}
  }
let accretionPreview_postRun = ({state, world, context}: context) =>
  linePreview(state.accretion, world, context.options.accretion)->Option.map(alert =>
    Rules.alerts([alert])
  )
let accretionCleared_updateState = ({state, event, world}: context) =>
  switch world.actor(Some(event.targetId)).id {
  | Some(id) if state.accretion.active->Dict.has(id) => {
      ...state,
      accretion: {...state.accretion, active: Input.remove(state.accretion.active, id)},
    }
  | _ => state
  }
let accretionNextHeal_condition = ({state} as context: context) =>
  inP3(context) && state.accretion.active->Dict.keysToArray->Array.length > 0
let accretionNextHeal_delayMs = ({event}: context) => event.durationMs
let accretionNextHeal_postRun = ({state, world, context}: context) =>
  nextHeal(state.accretion, world, context.options.accretion)->Option.map(alert =>
    Rules.alerts([alert])
  )

let rules = [
  bindEffect({
    id: "accretion-in-line",
    eventKind: GainsEffect,
    match: {effectId: Many(["BBC", "BBD", "BBE"])},
    condition: inP3,
    updateState: accretionInLine_updateState,
  }),
  bindEffect({
    id: "accretion-targets",
    eventKind: GainsEffect,
    match: {effectId: One("644")},
    condition: inP3,
    updateState: accretionTargets_updateState,
  }),
  Rules.effectDecision({
    id: "accretion-preview",
    eventKind: GainsEffect,
    match: {effectId: Many(["BBC", "BBD", "BBE"])},
    condition: inP3,
    delayMs: Fixed(200.0),
    suppressMs: Fixed(1000.0),
    task: {cancelOn: endKefkaPhase},
    postRun: accretionPreview_postRun,
  }),
  bindEffect({
    id: "accretion-cleared",
    eventKind: LosesEffect,
    match: {effectId: One("644")},
    condition: inP3,
    updateState: accretionCleared_updateState,
  }),
  Rules.effectDecision({
    id: "accretion-next-heal",
    eventKind: GainsEffect,
    match: {effectId: One("D2C")},
    condition: accretionNextHeal_condition,
    delayMs: Computed(accretionNextHeal_delayMs),
    suppressMs: Fixed(1000.0),
    task: {cancelOn: endKefkaPhase},
    postRun: accretionNextHeal_postRun,
  }),
]
