open EncounterDefinition
module Fight = P12sState
type state = Fight.state
type context = Fight.context
let athena = Fight.athena
let pallas = Fight.pallas

let canSwap = (player: Fight.player) => player.isRole("tank") || player.isJob("BLU")
let avoidCleaves = () => authoredAlert("global.avoidTankCleaves", ~options=info)

let warnFirstCleaves = ({state, event, world}: context): decision<state> => {
  let target = world.actor(Some(event.targetId)).id
  let player = world.player
  let alert = if player.matches(target) {
    authoredAlert("global.tankCleaveOnYou")
  } else if player.isRole("tank") {
    authoredAlert("global.tankSwap")
  } else if player.isRole("healer") || player.isJob("BLU") {
    authoredAlert("tankBusterCleaves")
  } else {
    avoidCleaves()
  }
  let glaukopis = target->Option.map(id => {Fight.id, hits: dict{}})->Null.fromOption
  {state: {...state, glaukopis}, alerts: [alert]}
}

let secondCleave: executionMatch = {abilityId: One("82FD"), source: athena}
// The effect owns its first row. Only a fresh execution can schedule a swap.
let rememberSecond = ({state, event}: context) => {
  ...state,
  glaukopis: state.glaukopis->Null.map(first => {
    let row = ActionTargets.read((event :> ActionTargets.fields))
    let batch = switch first.hits->Dict.get(row.key) {
    | Some(batch) => batch
    | None => ActionTargets.start((event :> ActionExecutions.fields))
    }
    let hits = Dict.copy(first.hits)
    hits->Dict.set(row.key, ActionTargets.observe(batch, row))
    {...first, hits}
  }),
}

let warnSwap = ({state, event, world}: context): decision<state> =>
  switch state.glaukopis->Null.toOption {
  | None => {}
  | Some(glaukopis) =>
    // Only a complete batch proves that the first tank missed the second hit.
    let firstTankMissed =
      glaukopis.hits
      ->Dict.get(ActionExecutions.actionExecutionKey((event :> ActionExecutions.fields)))
      ->Option.mapOr(false, second =>
        ActionTargets.complete(second) && !ActionTargets.includes(second, glaukopis.id)
      )
    let swap = canSwap(world.player) && world.player.matches(Some(glaukopis.id)) && firstTankMissed
    {
      state: {...state, glaukopis: Null.null},
      alerts: swap ? [authoredAlert("global.tankSwap")] : [],
    }
  }

let graspMarker = ({state, event}: context) =>
  Fight.markerId(state, event.markerId) == Some(Fight.graspMarker)
let rememberGrasp = ({state, event, world}: context) => {
  ...state,
  graspTarget: world.actor(Some(event.targetId)).id->Null.fromOption,
}

let warnGrasp = ({state, world}: context): decision<state> => {
  let target = state.graspTarget->Null.toOption
  let player = world.player
  let alert = if target->Option.isSome && player.matches(target) {
    authoredAlert("tankBusterCleavesOnYou")
  } else if canSwap(player) || player.isRole("healer") {
    authoredAlert("tankBusterCleaves")
  } else {
    avoidCleaves()
  }
  {state: {...state, graspTarget: Null.null}, alerts: [alert]}
}

let rules = [
  bindAbility({
    id: "glaukopis-first",
    eventKind: StartsUsing,
    match: {abilityId: One("82FC"), source: athena},
    postRun: warnFirstCleaves,
  }),
  bindAbility({
    id: "glaukopis-second",
    eventKind: ActionEffect,
    match: asCastMatch(secondCleave),
    updateState: rememberSecond,
  }),
  bindExecution({
    id: "glaukopis-swap",
    eventKind: ActionExecution,
    match: secondCleave,
    condition: ({state}: context) => state.glaukopis->Null.toOption->Option.isSome,
    delayMs: Fixed(100.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("glaukopis-first")}},
    postRun: warnSwap,
  }),
  bindMarkerObserver({
    id: "palladian-grasp-target",
    eventKind: HeadMarker,
    condition: graspMarker,
    updateState: rememberGrasp,
  }),
  bindAbility({
    id: "palladian-grasp",
    eventKind: StartsUsing,
    match: {abilityId: One("831A"), source: pallas},
    postRun: warnGrasp,
  }),
]
