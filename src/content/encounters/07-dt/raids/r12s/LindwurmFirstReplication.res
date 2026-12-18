open EncounterDefinition
module Fight = LindwurmState
module Model = LindwurmReplicationOneModel
module Rules = LindwurmRules
type context = Fight.context
type state = Fight.state

let fireClone = (world: Fight.world, id) =>
  ActorPositionEvidence.available(world.actorPosition, id, 1000.0)->Option.mapOr(false, point =>
    Float.mod(point.x, 1.0) != 0.0 ||
    Float.mod(point.y, 1.0) != 0.0 ||
    point.heading->Option.mapOr(false, heading => heading != 0.0)
  )
let assignment = (state: state, world: Fight.world) =>
  Model.replicationAssignment(state.replication1, world.player.id, Fight.completeParty(world))

type announced = {announced: int}
let replicationOneDebuffs_rule = Rules.localEffect({
  id: "replication-one-debuffs",
  eventKind: GainsEffect,
  match: {effectId: Many(["CFB", "B79"])},
  condition: ({state}: Fight.local<announced>) => !state.replication1.followup,
  initialLocalState: () => {announced: 0},
  updateState: ({event, state, world}: Fight.local<announced>) =>
    switch Fight.actorId(world, event.targetId) {
    | None => state
    | Some(id) =>
      let debuff: Model.debuff = event.effectId == "CFB" ? Dark : Fire
      {...state, replication1: Model.collectDebuff(state.replication1, id, debuff)}
    },
  postRun: ({event, world, localState}: Fight.local<announced>) =>
    if !world.player.matches(event.targetId) || localState.announced == 1 {
      None
    } else {
      let key = event.effectId == "CFB" ? "replicationDebuffDark" : "replicationDebuffFire"
      Some({localState: {announced: 1}, alerts: [authoredAlert(key, ~options=Rules.info)]})
    },
})

let replicationOneUnmarked_condition = ({state}: context) => !state.replication1.followup
let replicationOneUnmarked_postRun = ({state, world}: context): Rules.result =>
  switch assignment(state, world) {
  | Fire | Dark => None
  | Unmarked =>
    let diagnostic: option<diagnostic> = None
    Some({
      alerts: [authoredAlert("replicationDebuffUnmarked", ~options=Rules.info)],
      ?diagnostic,
    })
  | Unknown =>
    Some({
      alerts: [authoredAlert("replicationDebuffUncertain", ~options=Rules.info)],
      diagnostic: InsufficientEvidence,
    })
  }

let replicationOneFollowup_updateState = ({state}: context) => {
  ...state,
  replication1: {...state.replication1, followup: true},
}

let wingedScourge_postRun = ({event, state}: context): decision<state> => {
  let axis = event.abilityId == "B4DA" ? "NorthSouth" : "EastWest"
  if state.replication1.followup {
    Rules.infoAlert("replicationWinged" ++ axis ++ "Followup")
  } else {
    switch event.x {
    | CompassGeometry.Measured(x) =>
      let location = x < 87.0 || x > 113.0 ? "EastWest" : "NorthSouth"
      Rules.infoAlert("replicationWinged" ++ location ++ axis)
    | _ => Rules.insufficient
    }
  }
}

type finished = {finished: int}
let hasFire = (state: state) => Option.isSome(state.replication1.fireActor->Null.toOption)
let topTierSlamPlan_rule = Rules.localAbility({
  id: "top-tier-slam-plan",
  eventKind: ActionEffect,
  match: {abilityId: One("B4D9"), source: "Lindschrat"},
  condition: ({event, state, world, localState}: Fight.local<finished>) =>
    state.replication1.followup &&
    localState.finished != 1 &&
    (hasFire(state) || fireClone(world, event.sourceId)),
  initialLocalState: () => {finished: 0},
  delayMs: Fixed(1000.0),
  task: {key: _ => "locations", policy: KeepPending},
  updateState: ({event, state, world}: Fight.local<finished>) => {
    // Either fire clone establishes the pattern. Keep the first observed actor.
    if hasFire(state) || !fireClone(world, event.sourceId) {
      state
    } else {
      {
        ...state,
        replication1: {
          ...state.replication1,
          fireActor: world.actor(Some(event.sourceId)).reference,
        },
      }
    }
  },
  postRun: ({state, world}: Fight.local<finished>) => {
    let reference = state.replication1.fireActor
    let layout =
      reference
      ->Null.toOption
      ->Option.flatMap(actor =>
        world.actor(Some(actor.id)).matchesReference(reference)
          ? ActorPositionEvidence.available(
              world.actorPosition,
              actor.id,
              1000.0,
            )->Option.flatMap(point => Model.fireLayout({x: point.x, y: point.y}))
          : None
      )
    switch layout {
    | None => Some({diagnostic: InsufficientEvidence})
    | Some(layout) =>
      let assignment = assignment(state, world)
      let fire = assignment == Dark
      let key = switch assignment {
      | Dark => "replicationBaitFire"
      | Unknown => "replicationBaitUncertain"
      | _ => "replicationBaitDark"
      }
      let values = dict{
        "first": fire ? layout.fireIn : layout.darkIn,
        "second": fire ? layout.fireOut : layout.darkOut,
      }
      Some({
        localState: {finished: 1},
        alerts: [authoredAlert(key, ~options={severity: Info, values})],
      })
    }
  },
})

let rules = [
  replicationOneDebuffs_rule,
  Rules.effectDecision({
    id: "replication-one-unmarked",
    eventKind: GainsEffect,
    match: {effectId: Many(["CFB", "B79"])},
    condition: replicationOneUnmarked_condition,
    delayMs: Fixed(1300.0),
    suppressMs: Fixed(9999000.0),
    postRun: replicationOneUnmarked_postRun,
  }),
  bindAbility({
    id: "replication-one-followup",
    eventKind: ActionEffect,
    match: {abilityId: One("B527"), source: "Lindwurm"},
    suppressMs: Fixed(9999000.0),
    updateState: replicationOneFollowup_updateState,
  }),
  bindAbility({
    id: "winged-scourge",
    eventKind: StartsUsing,
    match: {abilityId: Many(["B4DA", "B4DB"]), source: "Lindschrat"},
    suppressMs: Fixed(1000.0),
    postRun: wingedScourge_postRun,
  }),
  topTierSlamPlan_rule,
]
