open EncounterDefinition
module Fight = AthenaSavageState
type state = Fight.state
type context = Fight.context
let athena = Fight.athena
let pallas = Fight.pallas

let canSwap = (player: Fight.player) => player.isRole("tank") || player.isJob("BLU")
let avoidCleaves = () => authoredAlert("global.avoidTankCleaves", ~options={severity: Info})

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
  let glaukopis = target->Option.map(id => {Fight.id, second: Null.null})->Null.fromOption
  {state: {...state, glaukopis}, alerts: [alert]}
}

let inGlaukopis = ({state}: context) => state.glaukopis->Null.toOption->Option.isSome
let rememberSecond = ({state, event, world}: context) =>
  switch state.glaukopis->Null.toOption {
  | None => state
  | Some(glaukopis) =>
    let action = Fight.executionKey(event)
    let second = glaukopis.second->Null.toOption
    if second->Option.mapOr(false, second => second.action != action) {
      state
    } else {
      let target = world.actor(Some(event.targetId)).id
      let indices = second->Option.mapOr([], second => second.targetIndices)
      let newTarget =
        target->Option.isSome &&
        event.targetIndex < event.targetCount &&
        !(indices->Array.includes(event.targetIndex))
      let followup: Fight.followup = {
        action,
        targetCount: Math.Int.max(
          second->Option.mapOr(0, second => second.targetCount),
          event.targetCount,
        ),
        targetIndices: newTarget ? indices->Array.concat([event.targetIndex]) : indices,
        hitFirstTank: second->Option.mapOr(false, second => second.hitFirstTank) ||
          target == Some(glaukopis.id),
      }
      {...state, glaukopis: Null.make({...glaukopis, second: Null.make(followup)})}
    }
  }

let warnSwap = ({state, world}: context): decision<state> =>
  switch state.glaukopis->Null.toOption {
  | None => {}
  | Some(glaukopis) =>
    // Only a complete batch proves that the first tank missed the second hit.
    let firstTankMissed =
      glaukopis.second
      ->Null.toOption
      ->Option.mapOr(false, second =>
        second.targetCount > 0 &&
        second.targetIndices->Array.length == second.targetCount &&
        !second.hitFirstTank
      )
    let swap = canSwap(world.player) && world.player.matches(Some(glaukopis.id)) && firstTankMissed
    {
      state: {...state, glaukopis: Null.null},
      alerts: swap ? [authoredAlert("global.tankSwap")] : [],
    }
  }

let graspMarker = ({state, event}: context) =>
  Fight.markerId(state, event.markerId) == Some(Int.toFloat(0x01d4))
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
    match: {abilityId: One("82FD"), source: athena},
    condition: inGlaukopis,
    updateState: rememberSecond,
  }),
  bindAbility({
    id: "glaukopis-swap",
    eventKind: ActionEffect,
    match: {abilityId: One("82FD"), source: athena},
    condition: inGlaukopis,
    suppressMs: Fixed(1000.0),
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
