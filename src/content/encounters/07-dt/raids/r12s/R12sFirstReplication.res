open EncounterDefinition
module Fight = R12sState
module Model = R12sReplicationOneModel
module Rules = R12sRules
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

type effect = {debuff: Model.debuff, message: string}
let debuffs = matchEffects([
  ("CFB", {debuff: Dark, message: "replicationDebuffDark"}),
  ("B79", {debuff: Fire, message: "replicationDebuffFire"}),
])

let beforeFollowup = (state: state) => !state.replication1.followup
type announced = {announced: int}
let replicationOneDebuffs_rule = Rules.localEffect({
  id: "replication-one-debuffs",
  eventKind: GainsEffect,
  match: {effectId: Many(debuffs.keys)},
  condition: ({state}: Fight.local<announced>) => beforeFollowup(state),
  initialLocalState: () => {announced: 0},
  updateState: ({event, state, world}: Fight.local<announced>) =>
    switch Fight.actorId(world, event.targetId) {
    | None => state
    | Some(id) =>
      let {debuff} = debuffs.require(event.effectId)
      {...state, replication1: Model.collectDebuff(state.replication1, id, debuff)}
    },
  postRun: ({event, world, localState}: Fight.local<announced>) =>
    if !world.player.matches(event.targetId) || localState.announced == 1 {
      None
    } else {
      let {message} = debuffs.require(event.effectId)
      Some({localState: {announced: 1}, alerts: [authoredAlert(message, ~options=info)]})
    },
})

let replicationOneUnmarked_postRun = ({state, world}: context): Rules.result =>
  switch assignment(state, world) {
  | Fire | Dark => None
  | Unmarked => Some(announce("replicationDebuffUnmarked", ~options=info))
  | Unknown =>
    Some(announce("replicationDebuffUncertain", ~options=info, ~diagnostic=InsufficientEvidence))
  }

let replicationOneFollowup_updateState = ({state}: context) => {
  ...state,
  replication1: {...state.replication1, followup: true},
}

let wingedScourge_postRun = ({event, state}: context): decision<state> => {
  let axis = event.abilityId == "B4DA" ? "NorthSouth" : "EastWest"
  if state.replication1.followup {
    announce("replicationWinged" ++ axis ++ "Followup", ~options=info)
  } else {
    switch event.x {
    | CompassGeometry.Measured(x) =>
      let location = x < 87.0 || x > 113.0 ? "EastWest" : "NorthSouth"
      announce("replicationWinged" ++ location ++ axis, ~options=info)
    | _ => Rules.insufficient
    }
  }
}

type finished = {finished: int}
let hasFire = (state: state) => Option.isSome(state.replication1.fireActor->Null.toOption)
let topTierSlamPlan_rule = Rules.localExecution({
  id: "top-tier-slam-plan",
  eventKind: ActionExecution,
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
  bindEffectDecision({
    id: "replication-one-unmarked",
    eventKind: GainsEffect,
    match: {effectId: Many(debuffs.keys)},
    condition: ({state}: context) => beforeFollowup(state),
    delayMs: Fixed(1300.0),
    suppressMs: Fixed(9999000.0),
    postRun: replicationOneUnmarked_postRun,
  }),
  bindExecution({
    id: "replication-one-followup",
    eventKind: ActionExecution,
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
