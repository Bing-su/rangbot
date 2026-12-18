open EncounterDefinition
open! TopState
module Rules = TopRules

let orders = matchEffects([("BBC", 1), ("BBD", 2), ("BBE", 3), ("D7B", 4)])
let assignedOrder = (state: state, player: Input.player) =>
  player.id
  ->Option.flatMap(id => state.beetle.inLine->Dict.get(id))
  ->Option.map(target => target.order)
let roundValues = round => dict{"number": Rules.numeric(round)}
let blasterAlert = (round, order) => {
  let (key, options) = switch order {
  | Some(order) if order == round => ("blasterTower", {durationMs: 7000.0})
  | Some(order) if abs(round - order) == 2 => ("blasterTether", {durationMs: 7000.0})
  | _ => ("round", Rules.info)
  }
  withValues(authoredAlert(key, ~options), roundValues(round))
}
let missileAlert = (round, order) => {
  let alert =
    order == Some(round)
      ? authoredAlert("missileSpread")
      : authoredAlert("round", ~options=Rules.info)
  withValues(alert, roundValues(round))
}

let inLineCollect_updateState = ({event, state}: context) =>
  switch orders.get(event.effectId) {
  | None => state
  | Some(order) =>
    let assigned: orderedTarget = {id: event.targetId, name: event.target, order}
    let inLine = Input.collect(state.beetle.inLine, event.targetId, assigned)
    {...state, beetle: {...state.beetle, inLine}}
  }
let inLineCleanup_updateState = ({state}: context) => {
  ...state,
  beetle: {...state.beetle, inLine: dict{}},
}
let inLinePartner_condition = ({state}: context) => state.phase == P1
let inLinePartner_postRun = ({state, world}: context): Rules.decision =>
  switch assignedOrder(state, world.player) {
  | None => {}
  | Some(order) =>
    let partner =
      state.beetle.inLine
      ->Dict.valuesToArray
      ->Array.find(target => target.order == order && !world.player.matches(target.id))
    let (key, values) = switch partner {
    | None => ("inLineUnknown", roundValues(order))
    | Some(partner) => (
        "inLinePartner",
        dict{"number": Rules.numeric(order), "player": Text(partner.name)},
      )
    }
    Rules.alerts([
      withValues(authoredAlert(key, ~options={...Rules.info, durationMs: 5000.0}), values),
    ])
  }
let blasterFirst_postRun = ({state, world}: context): Rules.decision =>
  switch assignedOrder(state, world.player) {
  | None => {}
  | Some(order) => Rules.alerts([blasterAlert(1, Some(order))])
  }
let blasterNext_postRun = ({event, state, world}: context): Rules.decision => {
  let key = Null.make(executionKey(event))
  if state.beetle.blasterAction == key {
    {}
  } else {
    let blaster = state.beetle.blaster + 1
    let round = blaster + 1
    {
      state: {...state, beetle: {...state.beetle, blaster, blasterAction: key}},
      alerts: round < 5 ? [blasterAlert(round, assignedOrder(state, world.player))] : [],
    }
  }
}
let missileFirst_postRun = ({state, world}: context) =>
  Rules.alerts([missileAlert(1, assignedOrder(state, world.player))])
let missileNext_postRun = ({state, world}: context): Rules.decision => {
  let missile = state.beetle.missile + 1
  let round = missile + 1
  {
    state: {...state, beetle: {...state.beetle, missile}},
    alerts: round < 5 ? [missileAlert(round, assignedOrder(state, world.player))] : [],
  }
}
let diffuseWaveCannonKyrios_condition = ({world} as context: context) =>
  world.player.isRole("tank") && markerNumber(context) == 23.0
let waveCannonKyrios_condition = context => isYou(context) && markerNumber(context) == 23.0
let solarRay_postRun = ({event, state, world}: context): Rules.decision => {
  let targets = addUnique(state.beetle.solarRay, event.targetId)
  let complete = targets->Array.length == 2
  let next = {...state, beetle: {...state.beetle, solarRay: complete ? [] : targets}}
  let alerts = if world.player.matches(event.targetId) {
    [authoredAlert("global.tankBusterOnYou")]
  } else if complete && !(targets->Array.some(world.player.matches)) {
    [authoredAlert("tankBusters", ~options=Rules.info)]
  } else {
    []
  }
  {state: next, alerts}
}

let rules = [
  bindEffect({
    id: "in-line-collect",
    eventKind: GainsEffect,
    match: {effectId: Many(orders.keys)},
    updateState: inLineCollect_updateState,
  }),
  bindAbility({
    id: "in-line-cleanup",
    eventKind: StartsUsing,
    match: {abilityId: Many(["7B03", "7B0B"]), source: omega},
    updateState: inLineCleanup_updateState,
  }),
  bindEffect({
    id: "in-line-partner",
    eventKind: GainsEffect,
    match: {effectId: Many(orders.keys)},
    condition: inLinePartner_condition,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(1000.0),
    postRun: inLinePartner_postRun,
  }),
  bindAbility({
    id: "blaster-first",
    eventKind: StartsUsing,
    match: {abilityId: One("7B07"), source: omega},
    postRun: blasterFirst_postRun,
  }),
  bindAbility({
    id: "blaster-next",
    eventKind: ActionEffect,
    match: {abilityId: One("7B08"), source: omega},
    postRun: blasterNext_postRun,
  }),
  bindAbility({
    id: "missile-first",
    eventKind: StartsUsing,
    match: {abilityId: One("7B0D"), source: omega},
    suppressMs: Fixed(1000.0),
    postRun: missileFirst_postRun,
  }),
  bindAbility({
    id: "missile-next",
    eventKind: ActionEffect,
    match: {abilityId: One("7B0E"), source: omega},
    suppressMs: Fixed(1000.0),
    postRun: missileNext_postRun,
  }),
  bindMarkerObserver({
    id: "diffuse-wave-cannon-kyrios",
    eventKind: HeadMarker,
    condition: diffuseWaveCannonKyrios_condition,
    suppressMs: Fixed(20000.0),
    alert: authoredAlert("kyriosCleaves"),
  }),
  bindMarkerObserver({
    id: "wave-cannon-kyrios",
    eventKind: HeadMarker,
    condition: waveCannonKyrios_condition,
    alert: authoredAlert("laserOnYou", ~options={severity: Info}),
  }),
  bindAbility({
    id: "solar-ray",
    eventKind: StartsUsing,
    match: {abilityId: Many(["7E6A", "7E6B"]), source: omega},
    postRun: solarRay_postRun,
  }),
]
