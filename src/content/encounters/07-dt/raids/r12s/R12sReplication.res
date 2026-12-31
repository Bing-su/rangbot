open EncounterDefinition
module Fight = R12sState
module Model = R12sReplicationModel
module Geometry = R12sGeometry
module Rules = R12sRules
type context = Fight.context
type state = Fight.state

let abilityFor = (id): option<Model.tetherAbility> =>
  switch id {
  | "016F" => Some(Projection)
  | "0170" => Some(Defamation)
  | "0171" => Some(Stack)
  | "0176" => Some(Boss)
  | _ => None
  }

let rotationKey = (value: Model.rotation) => (value :> string)
let initialTetherAlert = (direction, strategy: Model.strategy) =>
  switch (direction, strategy) {
  | (None, _) => authoredAlert("replicationGetany", ~options=info)
  | (Some(direction), NoneSelected) =>
    authoredAlert(
      "replicationGetClone",
      ~options={severity: Info, values: dict{"direction": direction}},
    )
  | (Some(direction), strategy) =>
    let instruction = Model.desiredTether(direction, strategy)
    let label = strategy == Dn ? "Direction" : "Clone"
    let rotation = instruction.rotation->Null.toOption->Option.mapOr("none", rotationKey)
    let key = "replicationGet" ++ Model.desiredKey(instruction.ability) ++ label
    authoredAlert(
      key,
      ~options={severity: Info, values: dict{"direction": direction, "rotation": rotation}},
    )
  }

let assignmentAlert = (assignment: Model.playerAssignment, strategy) => {
  let position = Model.initialPosition(assignment, strategy)
  let direction = assignment.tetherDirection->Null.toOption
  let ability = Model.assignmentKey(assignment.ability)
  let key = switch (position, direction) {
  | (None, None) => "replicationAssigned" ++ ability
  | (Some(_), None) => "replicationPlacementPosition"
  | (None, Some(_)) => "replicationPlacementDirection"
  | (Some(_), Some(_)) => "replicationPlacementDirectionPosition"
  }
  let values = dict{
    "ability": ability,
    "position": position->Option.getOr(""),
    "direction": direction->Option.getOr(""),
  }
  authoredAlert(key, ~options={severity: Info, values})
}

let announceAssignment = (state: state, playerId, strategy): decision<state> => {
  let current = state.replication2
  if current.assignmentAnnounced {
    {state: state}
  } else if current.collection.conflicting {
    {state, diagnostic: InsufficientEvidence}
  } else {
    let tether = Model.playerTether(current.collection, playerId)
    let personal = switch (tether, Model.playerClone(current.collection, playerId)) {
    | (Some(tether), Some(clone)) =>
      Some({
        Model.playerId: clone.playerId,
        cloneDirection: clone.direction,
        ability: Model.assignAbility(tether.ability),
        tetherDirection: tether.direction,
      })
    | _ => None
    }
    let next = {...state, replication2: {...current, assignmentAnnounced: true}}
    switch (Model.playerAssignment(current.plan, playerId)->Option.orElse(personal), tether) {
    | (Some(assignment), _) => {state: next, alerts: [assignmentAlert(assignment, strategy)]}
    | (None, Some(tether)) =>
      let key = "replicationAssigned" ++ Model.tetherKey(tether.ability)
      {state: next, alerts: [authoredAlert(key, ~options=info)]}
    | _ => {state, diagnostic: InsufficientEvidence}
    }
  }
}

let observeReenactment = (state: state) =>
  switch state.phase {
  | Replication2 => {...state, phase: Reenactment1}
  | Idyllic => {...state, phase: Reenactment2}
  | _ => state
  }

let observeReplication = (state: state, observedPull) =>
  if state.phase == Replication2 {
    {...state, replicationCounter: Null.make(2)}
  } else if observedPull || state.phase == Slaughtershed {
    Fight.advancePhase(state, Replication1)
  } else {
    // A cut start can see a later Replication with the same ID.
    state
  }

let observeStaging = (state: state, bossId) =>
  state.phase == Replication2
    ? {...state, replication2: {...state.replication2, bossId: Null.make(bossId)}}
    : state

let advanceLifecycle = (fallback, {event, state, world}: context) =>
  switch event.abilityId {
  | "B4D8" => observeReplication(state, Option.isSome(world.combatStart()))
  | "B4E1" => observeStaging(state, event.sourceId)
  | _ => fallback(event.abilityId, state)
  }
type castProgress = {
  match: castMatch,
  suppressMs: interval<context>,
  instance: Fight.event => string,
  updateState: context => state,
}
type effectProgress = {match: castMatch, updateState: context => state}
type understudy = {
  match: combatantNameMatch,
  condition: context => bool,
  updateState: context => state,
}
type lifecycleEvents = {
  @as("StartsUsing") cast: castProgress,
  @as("ActionEffect") effect: effectProgress,
  @as("AddedCombatant") added: understudy,
}

let lifecycleMatch: castMatch = {abilityId: Many(["B4D8", "B4E1", "B4EC"]), source: "Lindwurm"}
let replicationLifecycle_rule = bindEventGroup({
  id: "replication-lifecycle",
  events: (
    {
      cast: {
        match: lifecycleMatch,
        suppressMs: Fixed(1000.0),
        instance: Fight.abilityInstance,
        updateState: advanceLifecycle(
          (id, state) => id == "B4EC" ? observeReenactment(state) : state,
          _,
        ),
      },
      effect: {
        match: lifecycleMatch,
        updateState: advanceLifecycle((_, state) => observeReenactment(state), _),
      },
      added: {
        match: {name: "Understudy"},
        condition: ({state}: context) => state.phase == Replication1,
        updateState: ({state}: context) => {...state, phase: Replication2},
      },
    }: lifecycleEvents
  ),
})

let replicationTwoTethers_condition = ({state}: context) =>
  state.phase == Replication2 && Option.isNone(state.replication2.plan->Null.toOption)
let collectTether = (context: context, sourceId, playerId, direction) => {
  let {state, world, event} = context
  let current = state.replication2
  let collection = current.collection
  switch (event.id, state.replicationCounter->Null.toOption, playerId, direction) {
  | ("0175", Some(1), Some(playerId), Some(direction)) =>
    Model.collectClone(collection, {cloneId: sourceId, playerId, direction})
  | ("0175", Some(2), Some(playerId), direction) =>
    let actor = world.actor(Some(event.sourceId))
    let boss = current.bossId->Null.toOption->Option.mapOr(false, actor.matches)
    if boss || Option.isSome(direction) {
      let direction = boss ? Null.null : direction->Null.fromOption
      Model.collectLock(collection, {sourceId, playerId, direction})
    } else {
      collection
    }
  | _ =>
    switch abilityFor(event.id) {
    | Some(ability) if ability == Boss || Option.isSome(direction) =>
      let direction = ability == Boss ? Null.null : direction->Null.fromOption
      Model.collectAbility(collection, {sourceId, direction, ability})
    | _ => collection
    }
  }
}

let replicationTwoTethers_updateState = (context: context) => {
  let {state, world, event} = context
  let playerId = Fight.actorId(world, event.targetId)
  switch Fight.actorId(world, event.sourceId) {
  | Some(sourceId) if event.id != "0175" || Option.isSome(playerId) =>
    let collection = collectTether(
      context,
      sourceId,
      playerId,
      Geometry.actorDirection(world.actorPosition, event.sourceId),
    )
    {...state, replication2: {...state.replication2, collection}}
  | _ => state
  }
}
let replicationTwoTethers_postRun = (input: context): Rules.result => {
  let {event, state, world, context} = input
  let current = state.replication2
  let playerId = world.player.id
  let cloneDirection =
    Model.playerClone(current.collection, playerId)->Option.map(clone => clone.direction)
  let strategy = context.options.replication2Strategy
  if event.id == "0175" && state.replicationCounter->Null.toOption == Some(1) {
    if !Fight.isYou(input) {
      None
    } else {
      let key = Option.isNone(cloneDirection) ? "replicationClone" : "replicationCloneDirection"
      let values = dict{"direction": cloneDirection->Option.getOr("unknown")}
      Some({alerts: [authoredAlert(key, ~options={severity: Info, values})]})
    }
  } else if event.id != "0175" {
    current.initialAnnounced
      ? None
      : Some({
          state: {...state, replication2: {...current, initialAnnounced: true}},
          alerts: [initialTetherAlert(cloneDirection, strategy)],
        })
  } else {
    let plan = Model.solveReplication(current.collection, true)->Null.fromOption
    let next = {...state, replication2: {...current, plan}}
    // Personal locks warn at 100 ms. The full collection establishes absence.
    Some(
      Option.isNone(Model.playerTether(current.collection, playerId))
        ? announceAssignment(next, playerId, strategy)
        : {state: next},
    )
  }
}

type window = ResolveLocks
let resolveTethers = (input: Rules.timedContext<window>) =>
  switch input.capture.message {
  // The receipt update still collects late ability tethers while the first
  // lock holds the decision open, even at the exact deadline before a tick.
  | None if input.clock.pending(ResolveLocks) => None
  | None if input.event.id == "0175" && input.state.replicationCounter->Null.toOption == Some(2) =>
    Rules.schedule([After(200.0, ResolveLocks)])
  | None | Some(ResolveLocks) => Rules.finish(replicationTwoTethers_postRun(Rules.contextOf(input)))
  }

let replicationTwoPersonalLock_condition = (context: context) =>
  context.state.phase == Replication2 &&
  context.state.replicationCounter->Null.toOption == Some(2) &&
  Fight.isYou(context)
let replicationTwoPersonalLock_postRun = ({state, world, context}: context) =>
  announceAssignment(state, world.player.id, context.options.replication2Strategy)

let replicationTwoFirstCloneReplay_postRun = ({event, state, world}: context): decision<state> => {
  let near = event.abilityId == "B52E"
  let output =
    state.replication2.plan
    ->Null.toOption
    ->Option.flatMap(plan => Model.firstCloneReplay(plan, world.player.id, near))
  switch output {
  | None => {
      alerts: [
        authoredAlert(near ? "replicationReplayNear" : "replicationReplayFar", ~options=info),
      ],
      diagnostic: InsufficientEvidence,
    }
  | Some({messageKey, ?values}) => {
      alerts: [authoredAlert(messageKey, ~options={severity: Info, ?values})],
    }
  }
}

let heavySlam_postRun = ({state, world}: context): decision<state> => {
  let player = Model.playerAssignment(state.replication2.plan, world.player.id)
  let projection = switch player {
  | Some(player) => player.ability == Projection
  | None =>
    Model.playerTether(state.replication2.collection, world.player.id)->Option.mapOr(
      false,
      tether => tether.ability == Projection,
    )
  }
  announce(projection ? "replicationHeavySlamLookAway" : "replicationHeavySlam")
}

let replicationTwoSideReplayFollowup_rule = Instanced.executionDecision({
  id: "replication-two-side-replay-followup",
  eventKind: ActionExecution,
  match: {abilityId: Many(["B922", "BE5D", "B8E1"]), source: "Lindwurm"},
  instance: Fight.abilityInstance,
  suppressMs: Fixed(9999000.0),
  condition: ({state}: context) => state.phase == Reenactment1,
  postRun: ({event, state, world}: context): Rules.result =>
    switch state.replication2.plan->Null.toOption {
    | None => Some(Rules.insufficient)
    | Some(plan) =>
      let step: Model.replayStep = switch event.abilityId {
      | "B922" => Second
      | "BE5D" => Third
      | _ => Fourth
      }
      Model.cloneFollowup(plan, world.player.id, step)->Option.map(output => {
        let severity: severity = output.severity == Alert ? Alert : Info
        {alerts: [authoredAlert(output.messageKey, ~options={severity: severity})]}
      })
    },
})

let replicationTwoDnReplayFollowup_rule = Instanced.execution({
  id: "replication-two-dn-replay-followup",
  eventKind: ActionExecution,
  match: {abilityId: Many(["B8E1", "BBE3", "BE5D"]), source: "Lindwurm"},
  instance: Fight.abilityInstance,
  suppressMs: Fixed(9999000.0),
  condition: ({event, state}: context) =>
    state.phase == Reenactment1 &&
    state.replication2.plan
    ->Null.toOption
    ->Option.mapOr(false, plan => plan.detectedStrategy == Dn) &&
    (event.abilityId == "B8E1" || state.replication2.followupStarted),
  postRun: ({event, state}: context): decision<state> =>
    if event.abilityId == "B8E1" {
      {state: {...state, replication2: {...state.replication2, followupStarted: true}}}
    } else {
      announce(event.abilityId == "BBE3" ? "replicationCloneStacksEW" : "global.dirN")
    },
})

let rules = [
  replicationLifecycle_rule,
  Rules.timedTether({
    id: "replication-two-tethers",
    eventKind: Tether,
    match: {id: Many(["0175", "016F", "0170", "0171", "0176"])},
    condition: replicationTwoTethers_condition,
    updateState: replicationTwoTethers_updateState,
    postRun: resolveTethers,
  }),
  bindTether({
    id: "replication-two-personal-lock",
    eventKind: Tether,
    match: {id: One("0175")},
    condition: replicationTwoPersonalLock_condition,
    delayMs: Fixed(100.0),
    postRun: replicationTwoPersonalLock_postRun,
  }),
  bindAbility({
    id: "replication-two-first-clone-replay",
    eventKind: StartsUsing,
    match: {abilityId: Many(["B52E", "B52F"]), source: "Lindwurm"},
    postRun: replicationTwoFirstCloneReplay_postRun,
  }),
  bindExecution({
    id: "heavy-slam",
    eventKind: ActionExecution,
    match: {abilityId: One("B4E7"), source: "Lindwurm"},
    suppressMs: Fixed(1000.0),
    postRun: heavySlam_postRun,
  }),
  replicationTwoSideReplayFollowup_rule,
  replicationTwoDnReplayFollowup_rule,
]
