open EncounterDefinition
module Fight = R4sState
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

let conductionHit: castMatch = {abilityId: One("98CE"), source: boss}

// Open a packet once per helper execution. Later victims can only fill that packet.
let registerPacket = ({state, event, world}: context) =>
  switch (state.conduction->Null.toOption, world.actor(Some(event.sourceId)).id) {
  | (Some(packets), Some(sourceId)) =>
    let packet: Fight.conductionPacket = {
      sourceId,
      targets: ActionTargets.start((event :> ActionExecutions.fields)),
    }
    {...state, conduction: Null.make([...packets, packet])}
  | _ => state
  }

let rememberVictim = ({state, event}: context) =>
  switch state.conduction->Null.toOption {
  | None => state
  | Some(packets) =>
    let row = ActionTargets.read((event :> ActionTargets.fields))
    let packets = packets->Array.map(packet => {
      ...packet,
      targets: ActionTargets.observe(packet.targets, row),
    })
    {...state, conduction: Null.make(packets)}
  }

let warnFissures = ({state, world}: context): decision<state> => {
  let next = {...state, conduction: Null.null}
  let packets = state.conduction->Null.toOption->Option.getOr([])
  let behind =
    world.player.id->Option.mapOr(false, id =>
      packets->Array.some(packet => ActionTargets.includes(packet.targets, id))
    )
  // Four helpers attack. Collateral hits can make the victim count exceed four.
  let complete =
    packets->Array.length == 4 &&
    packets->Array.map(packet => packet.sourceId)->Set.fromArray->Set.size == 4 &&
    packets->Array.every(packet => ActionTargets.complete(packet.targets))
  if world.player.id->Option.isNone || (!behind && !complete) {
    {state: next, diagnostic: InsufficientEvidence}
  } else {
    {state: next, alerts: [authoredAlert(behind ? "fieldBehind" : "fieldFront")]}
  }
}

let rules = [
  onActionExecution(
    "fulminous-field",
    {abilityId: One("98D3"), source: "Wicked Thunder"},
    callout("fieldDodge", ~options={severity: Info}),
  ),
  bindExecution({
    id: "field-spread",
    eventKind: ActionExecution,
    match: {abilityId: Many(["90FE", "98CD"]), source: "Wicked Thunder"},
    suppressMs: Fixed(1000.0),
    postRun: warnSpread,
  }),
  bindExecution({
    id: "forked-fissures",
    eventKind: ActionExecution,
    match: conductionHit,
    updateState: ({state}: context) => {...state, conduction: Null.make([])},
    delayMs: Fixed(200.0),
    suppressMs: Fixed(1000.0),
    postRun: warnFissures,
  }),
  bindExecution({
    id: "conduction-attack",
    eventKind: ActionExecution,
    match: conductionHit,
    updateState: registerPacket,
  }),
  bindAbility({
    id: "conduction-collect",
    eventKind: ActionEffect,
    match: conductionHit,
    updateState: rememberVictim,
  }),
]
