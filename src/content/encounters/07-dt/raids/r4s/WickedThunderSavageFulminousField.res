open EncounterDefinition
module Fight = WickedThunderSavageState
type state = Fight.state
type context = Fight.context
let boss = Fight.boss

let warnSpread = ({state, event}: context): decision<state> =>
  if event.abilityId != "90FE" && state.fieldHits == 0 {
    {diagnostic: InsufficientEvidence}
  } else {
    let fieldHits = event.abilityId == "90FE" ? 1 : state.fieldHits + 1
    let alerts = fieldHits == 3 ? [authoredAlert("global.spread", ~options={severity: Info})] : []
    {state: {...state, fieldHits}, alerts}
  }

let rememberPacket = ({state, event, world}: context) =>
  switch (world.actor(Some(event.targetId)).id, world.actor(Some(event.sourceId)).id) {
  | (Some(id), Some(sourceId)) =>
    let targets = state.conductionTargets
    let conductionTargets = targets->Array.includes(id) ? targets : targets->Array.concat([id])
    let key = sourceId ++ ":" ++ event.actionSequence
    let packet: Fight.conductionPacket =
      state.conductionPackets
      ->Dict.get(key)
      ->Option.getOr({sourceId, count: event.targetCount, indices: []})
    let count =
      packet.count != event.targetCount || event.targetIndex >= event.targetCount ? 0 : packet.count
    let indices =
      packet.indices->Array.includes(event.targetIndex)
        ? packet.indices
        : packet.indices->Array.concat([event.targetIndex])
    let conductionPackets = Dict.copy(state.conductionPackets)
    conductionPackets->Dict.set(key, {...packet, count, indices})
    {...state, conductionTargets, conductionPackets}
  | _ => state
  }

let warnFissures = ({state, world}: context): decision<state> => {
  let next = {...state, conductionTargets: [], conductionPackets: Dict.make()}
  let behind = state.conductionTargets->Array.some(id => world.player.matches(Some(id)))
  let packets = state.conductionPackets->Dict.valuesToArray
  // Four helpers attack. Collateral hits can make the victim count exceed four.
  let complete =
    packets->Array.length == 4 &&
    packets->Array.map(packet => packet.sourceId)->Set.fromArray->Set.size == 4 &&
    packets->Array.every(packet => packet.count > 0 && packet.indices->Array.length == packet.count)
  if world.player.id->Option.isNone || (!behind && !complete) {
    {state: next, diagnostic: InsufficientEvidence}
  } else {
    {state: next, alerts: [authoredAlert(behind ? "fieldBehind" : "fieldFront")]}
  }
}

let rules = [
  bindAbility({
    id: "fulminous-field",
    eventKind: ActionEffect,
    match: {abilityId: One("98D3"), source: "Wicked Thunder"},
    alert: authoredAlert("fieldDodge", ~options={severity: Info}),
  }),
  bindAbility({
    id: "field-spread",
    eventKind: ActionEffect,
    match: {abilityId: Many(["90FE", "98CD"]), source: "Wicked Thunder"},
    suppressMs: Fixed(1000.0),
    postRun: warnSpread,
  }),
  bindAbility({
    id: "conduction-collect",
    eventKind: ActionEffect,
    match: {abilityId: One("98CE"), source: "Wicked Thunder"},
    updateState: rememberPacket,
  }),
  bindAbility({
    id: "forked-fissures",
    eventKind: ActionEffect,
    match: {abilityId: One("98CE"), source: "Wicked Thunder"},
    delayMs: Fixed(200.0),
    suppressMs: Fixed(1000.0),
    postRun: warnFissures,
  }),
]
