open EncounterDefinition
module Fight = R12sState
module Geometry = R12sGeometry
module Model = R12sIdyllicModel
module Strategy = R12sIdyllicStrategy
module Replication = R12sReplicationModel
module Rules = R12sRules
type context = Fight.context
type state = Fight.state

let fourAlert = (state: state, playerId, durationMs): decision<state> =>
  switch Model.visionFour(state.idyllic, playerId) {
  | None => Rules.insufficient
  | Some({first, second, personal}) =>
    let key = state.idyllic.pair > 3 ? "idyllicTowers" : "idyllicPair"
    let values = dict{"first": first, "second": second}
    let severity = personal ? Alert : Info
    {alerts: [authoredAlert(key, ~options={severity, durationMs, values})]}
  }

let stackAlert = (state: state, second): decision<state> =>
  switch (Model.visionStacks(state.idyllic, second), state.idyllic.spawned->Array.get(0)) {
  | (Some([first, second]), _) => {
      alerts: [
        authoredAlert(
          "idyllicStackDirections",
          ~options={values: dict{"first": first, "second": second}},
        ),
      ],
    }
  | (_, Some(first)) =>
    let cardinal = Geometry.cardinals->Array.includes(first.direction) != second
    announce(cardinal ? "idyllicStackCardinals" : "idyllicStackIntercardinals")
  | _ => Rules.insufficient
  }

type tetherKind = Clone | Lock | Ability
let collectTether = (kind, {event, world, state}: context) => {
  let direction = Geometry.actorDirection(world.actorPosition, event.sourceId)
  switch (Fight.actorId(world, event.sourceId), Fight.actorId(world, event.targetId), direction) {
  | (Some(sourceId), Some(playerId), Some(direction)) =>
    let collection = state.idyllic.collection
    let collection = switch kind {
    | Clone => Replication.collectClone(collection, {cloneId: sourceId, playerId, direction})
    | Lock =>
      Replication.collectLock(collection, {sourceId, playerId, direction: Null.make(direction)})
    | Ability =>
      let ability: Replication.tetherAbility = event.id == "0170" ? Defamation : Stack
      Replication.collectAbility(collection, {sourceId, direction: Null.make(direction), ability})
    }
    // Understudy assignments anchor the first vision. Refreshes keep the observed progress.
    let vision = switch (kind, state.idyllic.vision->Null.toOption) {
    | (Clone, None) => Null.make(0)
    | _ => state.idyllic.vision
    }
    let idyllic = {...state.idyllic, collection, vision}
    let plan = switch idyllic.plan->Null.toOption {
    | Some(plan) => Null.make(plan)
    | None => Model.solveIdyllic(idyllic)->Null.fromOption
    }
    {...state, idyllic: {...idyllic, plan}}
  | _ => state
  }
}

let initialTether = (state: state, playerId, strategy) => {
  let collection = state.idyllic.collection
  let first = Model.abilityAt(collection, Null.make("N"))
  let options: calloutOptions = {severity: Info, durationMs: 7000.0}
  switch first {
  | Some(first) if !collection.conflicting =>
    let clone = Replication.playerClone(collection, playerId)
    let plan =
      clone->Option.flatMap(clone => Strategy.idyllicTetherPlan(strategy, clone.direction, first))
    switch plan {
    | None =>
      let key = Option.isNone(clone) ? "idyllicGetLater" : "idyllicGetLaterClone"
      let values = dict{
        "later": Model.abilityKey(first),
        "clone": clone->Option.mapOr("N", clone => clone.direction),
      }
      authoredAlert(key, ~options={...options, speechKey: key, values})
    | Some({messageKey, values}) =>
      authoredAlert(
        messageKey,
        ~options={...options, speechKey: "idyllicGetTetherSpeech"},
      )->withValues(
        dict{
          "desired": Text(Model.abilityKey(values.desired)),
          "group": Text(Strategy.sideKey(values.group)),
          "order": Numeric(Int.toFloat(values.order)),
          "direction": Text(values.direction),
          "clone": Text(values.clone),
          "later": Text(Model.abilityKey(values.later)),
        },
      )
    }
  | _ => authoredAlert("idyllicGetTether", ~options)
  }
}

let observeVision = (state: state, vision) =>
  switch state.idyllic.vision->Null.toOption {
  | Some(current) if current >= vision => state
  | _ => {...state, idyllic: {...state.idyllic, vision: Null.make(vision)}}
  }

let idyllicVisionProgress_updateState = ({event, state}: context) =>
  switch event.abilityId {
  | "BE95" => state.phase == Idyllic ? observeVision(state, 3) : state
  | "B4F2" => observeVision(Fight.advancePhase(state, Idyllic), 3)
  | "B51C" => observeVision(Fight.advancePhase(state, Idyllic), 5)
  | _ => state.phase == Idyllic || state.phase == Reenactment2 ? observeVision(state, 6) : state
  }
let idyllicFinalVisionProgress_updateState = ({state}: context) =>
  observeVision(Fight.advancePhase(state, Reenactment2), 8)

let twistedVision_updateState = ({state}: context) =>
  state.idyllic.vision
  ->Null.toOption
  ->Option.mapOr(state, vision => observeVision(state, vision + 1))

let sidesKey = (sides, platform, fallback, prefix) =>
  switch (sides->Null.toOption, platform->Null.toOption) {
  | (Some(sides), Some(platform)) => prefix ++ Model.dodgeKey(sides) ++ platform
  | _ => fallback
  }

let twistedVision_postRun = ({event, state, world}: context): Rules.result =>
  switch state.idyllic.vision->Null.toOption {
  | None => Some(Rules.insufficient)
  | Some(4) => Some(fourAlert(state, world.player.id, 10000.0))
  | Some(5) =>
    let key =
      R12sMeteorRules.towerAssignment(state, world)->Option.mapOr("idyllicCheckTower", assignment =>
        "idyllic" ++ R12sMeteorRules.towerKey(assignment) ++ "Tower"
      )
    Some({alerts: [authoredAlert(key, ~options={durationMs: event.castTimeMs +. 4100.0})]})
  | Some(7) =>
    let pattern = state.idyllic.visionSeven
    let key = sidesKey(pattern.sides, pattern.platform, "idyllicSafePlatform", "idyllicPlatform")
    Some({
      alerts: [
        authoredAlert(key, ~options={severity: Info, durationMs: event.castTimeMs +. 4500.0}),
      ],
    })
  | Some(8) => Some(stackAlert(state, true))
  | _ => None
  }

type announced = {announced: int}
let idyllicSpawnOrder_rule = Rules.localExtraControl({
  id: "idyllic-spawn-order",
  eventKind: ActorControlExtra,
  match: {category: One("0197"), param1: One("11D2")},
  condition: ({state}: Fight.local<announced>) => state.phase == Idyllic,
  initialLocalState: () => {announced: 0},
  updateState: ({state, event, world}: Fight.local<announced>) => {
    let actor = world.actor(Some(event.id))
    let direction = Geometry.actorDirection(world.actorPosition, event.id)
    switch (actor.id, direction) {
    | (Some(id), Some(direction))
      if !(state.idyllic.spawned->Array.some(clone => actor.matches(clone.id))) =>
      let spawned = state.idyllic.spawned->Array.concat([{Model.id, direction}])
      {...state, idyllic: {...state.idyllic, spawned}}
    | _ => state
    }
  },
  postRun: ({state, localState}: Fight.local<announced>) =>
    switch state.idyllic.spawned->Array.get(0) {
    | Some(first) if localState.announced != 1 =>
      let key =
        Geometry.cardinals->Array.includes(first.direction)
          ? "idyllicFirstCardinal"
          : "idyllicFirstIntercardinal"
      Some({localState: {announced: 1}, alerts: [authoredAlert(key, ~options=info)]})
    | _ => None
    },
})

let targetId = (event: Fight.event) => event.targetId
let idyllicCloneTethers_rule = Instanced.tetherDecision({
  id: "idyllic-clone-tethers",
  eventKind: Tether,
  match: {id: One("0175"), source: "Understudy"},
  condition: Fight.isIdyllic,
  updateState: collectTether(Clone, _),
  instance: targetId,
  suppressMs: Fixed(1000.0),
  postRun: (context: context) => {
    if Fight.isYou(context) {
      let direction = Geometry.actorDirection(context.world.actorPosition, context.event.sourceId)
      let key = Option.isNone(direction) ? "idyllicCloneTether" : "idyllicCloneTetherDirection"
      let values = dict{"direction": direction->Option.getOr("N")}
      Some({alerts: [authoredAlert(key, ~options={severity: Info, values})]})
    } else {
      None
    }
  },
})

let idyllicAbilityTethers_rule = Instanced.tetherDecision({
  id: "idyllic-ability-tethers",
  eventKind: Tether,
  match: {id: Many(["0170", "0171"])},
  condition: Fight.isIdyllic,
  updateState: collectTether(Ability, _),
  instance: (event: Fight.event) => event.id ++ ":" ++ event.targetId,
  suppressMs: Fixed(1000.0),
  delayMs: Fixed(100.0),
  postRun: (input: context) => {
    let {state, world, context} = input
    Fight.isYou(input)
      ? Some({
          alerts: [initialTether(state, world.player.id, context.options.replication4Strategy)],
        })
      : None
  },
})

let idyllicLockedTethers_rule = Instanced.tetherDecision({
  id: "idyllic-locked-tethers",
  eventKind: Tether,
  match: {id: One("0175"), source: "Lindschrat"},
  condition: Fight.isIdyllic,
  updateState: collectTether(Lock, _),
  instance: targetId,
  suppressMs: Fixed(1000.0),
  delayMs: Fixed(100.0),
  postRun: (context: context) => {
    let {state, event, world} = context
    if !Fight.isYou(context) {
      None
    } else {
      let tether = Replication.playerTether(state.idyllic.collection, world.player.id)
      switch tether {
      | Some({ability: (Stack | Defamation) as ability}) =>
        let direction = Geometry.actorDirection(world.actorPosition, event.sourceId)
        let origin = state.idyllic.cleaveOrigin->Null.toOption
        let suffix = Option.isSome(direction) && Option.isSome(origin) ? "Direction" : ""
        let key = "idyllicLocked" ++ Replication.tetherKey(ability) ++ suffix
        let values = dict{
          "direction": direction->Option.getOr("N"),
          "origin": origin->Option.getOr("N"),
        }
        Some({alerts: [authoredAlert(key, ~options={durationMs: 8000.0, values})]})
      | _ => Some(Rules.insufficient)
      }
    }
  },
})

let idyllicCasts = matchAbility([
  ("B50F", #EastWestGusher),
  ("B510", #NorthSouthGusher),
  ("B511", #SnakingKick),
])

let idyllicActors_updateState = ({event, state}: context) => {
  let idyllic = state.idyllic
  let actors = idyllic.actors
  let id = Null.make(event.sourceId)
  let cast = idyllicCasts.require(event.abilityId)
  let actors = switch cast {
  | #EastWestGusher => {...actors, ew: id}
  | #NorthSouthGusher => {...actors, ns: id}
  | #SnakingKick => {...actors, snaking: id}
  }
  let origin = switch (cast, event.y) {
  | (#NorthSouthGusher, CompassGeometry.Measured(y)) => Null.make(y < 100.0 ? "N" : "S")
  | _ => idyllic.cleaveOrigin
  }
  {...state, idyllic: {...idyllic, actors, cleaveOrigin: origin}}
}
let idyllicActors_postRun = ({event, state}: context): Rules.result =>
  switch (idyllicCasts.require(event.abilityId), state.idyllic.cleaveOrigin->Null.toOption) {
  | (#NorthSouthGusher, Some(direction)) =>
    Some({
      alerts: [
        authoredAlert(
          "idyllicGusher",
          ~options={severity: Info, values: dict{"direction": direction}},
        ),
      ],
    })
  | _ => None
  }

let visionFourPairs_condition = ({state}: context) =>
  state.idyllic.vision->Null.toOption == Some(4) && state.idyllic.pair < 4
let visionFourPairs_updateState = ({state}: context) => {
  ...state,
  idyllic: {...state.idyllic, pair: state.idyllic.pair + 1},
}
let visionFourPairs_postRun = ({state, world}: context) =>
  fourAlert(state, world.player.id, state.idyllic.pair == 4 ? 5000.0 : 3000.0)

let matchesClone = (world: Fight.world, sourceId, expected) =>
  expected->Null.toOption->Option.mapOr(false, world.actor(Some(sourceId)).matches)

let temporalEight_rule = Instanced.executionDecision({
  id: "temporal-eight",
  eventKind: ActionExecution,
  match: {abilityId: One("B51D"), source: "Lindschrat"},
  condition: ({state, event, world}: context) =>
    matchesClone(world, event.sourceId, state.idyllic.actors.ew) ||
    matchesClone(world, event.sourceId, state.idyllic.actors.ns),
  suppressMs: Fixed(1000.0),
  instance: (event: Fight.event) => event.sourceId,
  updateState: ({state, event, world}: context) => {
    let sides: Model.dodge = matchesClone(world, event.sourceId, state.idyllic.actors.ew)
      ? FrontBack
      : Sides
    {...state, idyllic: {...state.idyllic, visionEight: Null.make(sides)}}
  },
  postRun: ({state}: context) =>
    state.idyllic.visionEight
    ->Null.toOption
    ->Option.map(sides => announce("idyllicLater" ++ Model.dodgeKey(sides), ~options=info)),
})

let temporalSeven_updateState = ({state, event, world}: context) => {
  let actors = state.idyllic.actors
  let current = state.idyllic.visionSeven
  let sides = if matchesClone(world, event.sourceId, actors.ns) {
    Null.make(Model.Sides)
  } else if matchesClone(world, event.sourceId, actors.ew) {
    Null.make(Model.FrontBack)
  } else {
    current.sides
  }
  let platform = switch (matchesClone(world, event.sourceId, actors.snaking), event.x) {
  | (true, CompassGeometry.Measured(x)) => Null.make(x < 100.0 ? "E" : "W")
  | _ => current.platform
  }
  {...state, idyllic: {...state.idyllic, visionSeven: {...current, sides, platform}}}
}
let temporalSeven_postRun = ({state}: context): Rules.result => {
  let pattern = state.idyllic.visionSeven
  switch (pattern.sides->Null.toOption, pattern.platform->Null.toOption) {
  | (Some(sides), Some(platform)) if !pattern.announced =>
    let idyllic = {...state.idyllic, visionSeven: {...pattern, announced: true}}
    let key = "idyllicLater" ++ Model.dodgeKey(sides) ++ platform
    Some({state: {...state, idyllic}, alerts: [authoredAlert(key, ~options=info)]})
  | _ => None
  }
}

let visionSixStacks_condition = ({state}: context) => state.idyllic.vision->Null.toOption == Some(6)
let visionSixStacks_postRun = ({state}: context) => stackAlert(state, false)
let visionEightCleaves_condition = ({state}: context) =>
  state.idyllic.vision->Null.toOption == Some(8)
let visionEightCleaves_postRun = ({state}: context): Rules.result =>
  state.idyllic.visionEight
  ->Null.toOption
  ->Option.map(sides => {
    state: {...state, idyllic: {...state.idyllic, visionEight: Null.null}},
    alerts: [authoredAlert("idyllicDodge" ++ Model.dodgeKey(sides))],
  })

let rules = [
  bindExecution({
    id: "idyllic-vision-progress",
    eventKind: ActionExecution,
    match: {abilityId: Many(["BE95", "B4F2", "B51C", "B4EC"]), source: "Lindwurm"},
    updateState: idyllicVisionProgress_updateState,
  }),
  bindExecution({
    id: "idyllic-final-vision-progress",
    eventKind: ActionExecution,
    match: {abilityId: One("B51E"), source: "Lindschrat"},
    updateState: idyllicFinalVisionProgress_updateState,
  }),
  bindAbilityDecision({
    id: "twisted-vision",
    eventKind: StartsUsing,
    match: {abilityId: One("BBE2"), source: "Lindwurm"},
    suppressMs: Fixed(1000.0),
    updateState: twistedVision_updateState,
    postRun: twistedVision_postRun,
  }),
  idyllicSpawnOrder_rule,
  idyllicCloneTethers_rule,
  idyllicAbilityTethers_rule,
  idyllicLockedTethers_rule,
  bindAbilityDecision({
    id: "idyllic-actors",
    eventKind: StartsUsing,
    match: {abilityId: Many(idyllicCasts.keys), source: "Lindschrat"},
    updateState: idyllicActors_updateState,
    postRun: idyllicActors_postRun,
  }),
  bindExecution({
    id: "vision-four-pairs",
    eventKind: ActionExecution,
    match: {abilityId: Many(["B519", "B517"]), source: "Lindschrat"},
    condition: visionFourPairs_condition,
    suppressMs: Fixed(1000.0),
    updateState: visionFourPairs_updateState,
    postRun: visionFourPairs_postRun,
  }),
  temporalEight_rule,
  bindCastExtraDecision({
    id: "temporal-seven",
    eventKind: AbilityExtra,
    match: {id: One("B4D9")},
    updateState: temporalSeven_updateState,
    postRun: temporalSeven_postRun,
  }),
  bindExecution({
    id: "vision-six-stacks",
    eventKind: ActionExecution,
    match: {abilityId: One("BBE2"), source: "Lindwurm"},
    condition: visionSixStacks_condition,
    suppressMs: Fixed(1000.0),
    postRun: visionSixStacks_postRun,
  }),
  bindExecutionDecision({
    id: "vision-eight-cleaves",
    eventKind: ActionExecution,
    match: {abilityId: One("BE5D"), source: "Lindwurm"},
    condition: visionEightCleaves_condition,
    postRun: visionEightCleaves_postRun,
  }),
]
