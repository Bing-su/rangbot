open EncounterDefinition
open! MadState
module Rules = MadRules
module Assignment = MadBlackHoleAssignments
open MadPhase

let hole = "Black Hole"
let tetherCount = round =>
  switch round {
  | 1 | 10 => Some(1)
  | 2 | 9 => Some(2)
  | 3 | 6 => Some(3)
  | _ => None
  }
let update = (state: state, blackHoles: blackHoles) => {...state, blackHoles}
let recordPosition = (state: state, world: Input.world, id, point) =>
  switch (
    world.actor(Some(id)).reference->Null.toOption,
    point->Option.flatMap(Compass.bearingRadians(center, _)),
  ) {
  | (Some(actor), Some(bearing)) =>
    let positions = Input.collect(
      state.blackHoles.positions,
      actor.id,
      {actor, direction: Input.direction4(bearing)},
    )
    update(state, {...state.blackHoles, positions})
  | _ => state
  }
let recordTether = (state: state, world: Input.world, id) => {
  let holes = state.blackHoles
  switch (world.actor(Some(id)).id, holes.nextRound->Null.toOption) {
  | (Some(actor), Some(round))
    if tetherCount(round)->Option.isSome &&
    holes.announced != round &&
    holes.tethers->Dict.get(actor) != Some(round) =>
    update(state, {...holes, tethers: Input.collect(holes.tethers, actor, round)})
  | _ => state
  }
}
let tetherDirections = (holes: blackHoles, world: Input.world, round) => {
  let observed =
    holes.tethers
    ->Dict.toArray
    ->Array.filterMap(((id, tetherRound)) => {
      switch holes.positions->Dict.get(id) {
      | Some(position)
        if tetherRound == round &&
          world.actor(Some(id)).matchesReference(Null.make(position.actor)) =>
        Some(position.direction)
      | _ => None
      }
    })
    ->Set.fromArray
  Assignment.clockwiseHoles(observed, holes.kefkaSide)
}
let genericTethers = (round, directions) => {
  let round = Rules.numeric(round)
  let dir1 = Text(directions->Array.get(0)->Option.getOr("Unknown"))
  let (key, values) = switch (directions->Array.get(1), directions->Array.get(2)) {
  | (None, _) => ("blackHoleOne", dict{"round": round, "dir1": dir1})
  | (Some(dir2), None) => ("blackHoleTwo", dict{"round": round, "dir1": dir1, "dir2": Text(dir2)})
  | (Some(dir2), Some(dir3)) => (
      "blackHoleThree",
      dict{"round": round, "dir1": dir1, "dir2": Text(dir2), "dir3": Text(dir3)},
    )
  }
  withValues(authoredAlert(key, ~options=Rules.info), values)
}

let tetherPreview = (state: state, world, options): option<Rules.decision> => {
  let holes = state.blackHoles
  switch holes.nextRound->Null.toOption {
  | Some(round) if holes.announced != round =>
    switch tetherCount(round) {
    | None => None
    | Some(expected) =>
      let directions = tetherDirections(holes, world, round)
      if (
        expected != directions->Array.length &&
          (expected != 1 || !(holes.tethers->Dict.valuesToArray->Array.includes(round)))
      ) {
        None
      } else {
        let alert = switch Assignment.blackHoleAssignment(
          state,
          world,
          round,
          directions,
          options,
        ) {
        | Some(alert) => alert
        | None => genericTethers(round, directions)
        }
        Some({state: update(state, {...holes, announced: round}), alerts: [alert]})
      }
    }
  | _ => None
  }
}
let blackHoleMaxCast_updateState = ({state, event, world}: context) =>
  update(state, {...state.blackHoles, kefka: world.actor(Some(event.sourceId)).reference})
let blackHoleMaxHit_condition = ({state} as context: context) =>
  inP3(context) && state.blackHoles.nextRound->Null.toOption->Option.isNone
let blackHoleMaxHit_updateState = ({state, event, world}: context) =>
  update(
    state,
    {
      ...state.blackHoles,
      nextRound: Null.make(1),
      kefka: world.actor(Some(event.sourceId)).reference,
    },
  )
let blackHoleOpening_condition = ({state} as context: context) =>
  inP3(context) && !state.blackHoles.openingCastSeen
let blackHoleOpening_updateState = ({state}: context) => {
  let nextRound = state.blackHoles.nextRound->Null.toOption->Option.getOr(1)->Null.make
  update(state, {...state.blackHoles, openingCastSeen: true, nextRound})
}
let blackHoleFirstTripleCheckpoint_condition = ({state} as context: context) =>
  // The slap after the opening pair resolves leads into the first triple.
  inP3(context) &&
  state.blackHoles.openingCastSeen &&
  state.blackHoles.announced == 2 &&
  state.blackHoles.nextRound->Null.toOption == Some(2)
let setRound = round =>
  ({state}: context) => update(state, {...state.blackHoles, nextRound: Null.make(round)})
let blackHoleSecondTripleCheckpoint_condition = ({state} as context: context) =>
  inP3(context) && state.blackHoles.nextRound->Null.toOption->Option.getOr(0) < 6
let blackHolePositions_updateState = ({state, event, world}: context) =>
  recordPosition(state, world, event.id, Input.point(event.x, event.y))
let blackHoleMemoryPositions_condition = ({event} as context: context) =>
  inP3(context) && event.change == "Add" && MemoryFields.memoryNpcId(memory(event)) == Some("4C38")
let blackHoleMemoryPositions_updateState = ({state, event, world}: context) => {
  let point =
    MemoryFields.memoryPosition(memory(event))->Option.map(({x, y}): Compass.point => {x, y})
  recordPosition(state, world, event.id, point)
}

type spawn = SpawnNpcExtra
type spawnMatch = {tetherId: abilities}
external bindSpawn: logRule<spawn, spawnMatch, context, state, option<Rules.decision>> => trigger =
  "%identity"
let preview = ({state, world, context}: context) => tetherPreview(state, world, context.options)
let blackHoleSpawnTether = bindSpawn({
  id: "black-hole-spawn-tether",
  eventKind: SpawnNpcExtra,
  match: {tetherId: One("0054")},
  condition: inP3,
  updateState: ({state, event, world}) => recordTether(state, world, event.id),
  delayMs: Fixed(100.0),
  task: {cancelOn: endKefkaPhase},
  postRun: preview,
})
let blackHoleNetworkTether_updateState = ({state, event, world}: context) =>
  recordTether(state, world, event.sourceId)
let blackHoleNetworkTether_delayMs = ({state}: context) =>
  state.blackHoles.nextRound->Null.toOption == Some(2) ? 0.0 : 100.0
let blackHoleNothingness_postRun = ({state, world, context}: context): option<Rules.decision> => {
  let holes = state.blackHoles
  switch holes.nextRound->Null.toOption {
  | Some(previous) if previous <= 10 =>
    let round = previous + 1
    let next = update(state, {...holes, nextRound: Null.make(round)})
    let alerts = switch round {
    | 11 =>
      let options = {...Rules.info, durationMs: 8600.0}
      let alert = switch holes.kefkaSide->Null.toOption {
      | None => authoredAlert("blackHoleBaitPuddles", ~options)
      | Some(dir) =>
        authoredAlert("blackHoleBaitPuddlesAt", ~options={...options, values: dict{"dir": dir}})
      }
      [alert]
    | 4 | 5 | 7 | 8 =>
      let layout = round < 6 ? 3 : 6
      let directions = tetherDirections(holes, world, layout)
      switch Assignment.blackHoleAssignment(state, world, round, directions, context.options) {
      | Some(alert) => [alert]
      | None => [
          withValues(
            authoredAlert("blackHolePulse", ~options=Rules.info),
            dict{"round": Rules.numeric(round)},
          ),
        ]
      }
    | _ => []
    }
    Some({state: next, alerts})
  | _ => None
  }
}

type teleportCapture = {kefka: actorReference}
external captureTeleport: positionRule<
  extraControl,
  extraControlMatch,
  captured<teleportCapture>,
  state,
  Rules.decision,
  teleportCapture,
> => trigger = "%identity"
let kefkaTeleport = captureTeleport({
  id: "black-hole-kefka-teleport",
  eventKind: ActorControlExtra,
  match: {category: One("0197"), param1: One("1E44")},
  condition: ({state, world, event}) =>
    state.phase == P3 && world.actor(Some(event.id)).matchesReference(state.blackHoles.kefka),
  capture: ({state}) => {kefka: state.blackHoles.kefka},
  delayMs: Fixed(100.0),
  task: {cancelOn: endKefkaPhase},
  postRun: ({state, capture, world}) => {
    let holes = state.blackHoles
    let dir =
      PositionEvidence.sample(
        Input.positionWorld(world),
        capture.kefka,
        {maxAgeMs: 900.0, required: "heading"},
        None,
      )
      ->Option.flatMap(sample => sample.heading)
      ->Option.map(heading =>
        rotate8(Input.direction8(Compass.headingBearingRadians(heading)), 4.0)
      )
    let atWhiteHole = holes.nextRound->Null.toOption == Some(9)
    let whiteHole = atWhiteHole && !holes.whiteHoleAnnounced
    let next = update(
      state,
      {
        ...holes,
        kefkaSide: dir->Null.fromOption,
        whiteHoleAnnounced: holes.whiteHoleAnnounced || whiteHole,
      },
    )
    let alerts = switch (whiteHole, atWhiteHole, dir) {
    | (true, _, None) => [authoredAlert("whiteHoleHeal", ~options={durationMs: 9100.0})]
    | (true, _, Some(dir)) => [
        authoredAlert(
          "whiteHoleHealKefka",
          ~options={durationMs: 9100.0, values: dict{"dir": dir}},
        ),
      ]
    | (false, false, Some(dir)) => [
        authoredAlert("blackHoleKefkaSide", ~options={...Rules.info, values: dict{"dir": dir}}),
      ]
    | _ => []
    }
    {state: next, alerts}
  },
})
let whiteHoleCastFallback_postRun = ({state}: context): Rules.decision => {
  let holes = state.blackHoles
  let nextRound = max(holes.nextRound->Null.toOption->Option.getOr(0), 9)->Null.make
  {
    state: update(state, {...holes, whiteHoleAnnounced: true, nextRound}),
    alerts: holes.whiteHoleAnnounced ? [] : [authoredAlert("whiteHoleHeal")],
  }
}

let rules = [
  bindAbility({
    id: "black-hole-max-cast",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: One("BAE5")},
    condition: inP3,
    updateState: blackHoleMaxCast_updateState,
  }),
  bindAbility({
    id: "black-hole-max-hit",
    eventKind: ActionEffect,
    match: {source: kefka, abilityId: One("BAE5")},
    condition: blackHoleMaxHit_condition,
    updateState: blackHoleMaxHit_updateState,
  }),
  bindAbility({
    id: "black-hole-opening",
    eventKind: ActionEffect,
    match: {source: exdeath, abilityId: One("BAFB")},
    condition: blackHoleOpening_condition,
    updateState: blackHoleOpening_updateState,
  }),
  bindExecution({
    id: "black-hole-first-triple-checkpoint",
    eventKind: ActionExecution,
    match: {source: kefka, abilityId: One("BAE9")},
    condition: blackHoleFirstTripleCheckpoint_condition,
    updateState: setRound(3),
  }),
  bindExecution({
    id: "black-hole-second-triple-checkpoint",
    eventKind: ActionExecution,
    match: {source: kefka, abilityId: One("C4BA")},
    condition: blackHoleSecondTripleCheckpoint_condition,
    updateState: setRound(6),
  }),
  bindCombatantName({
    id: "black-hole-positions",
    eventKind: AddedCombatant,
    match: {name: hole},
    condition: inP3,
    updateState: blackHolePositions_updateState,
  }),
  bindMemoryObserver({
    id: "black-hole-memory-positions",
    eventKind: CombatantMemory,
    condition: blackHoleMemoryPositions_condition,
    updateState: blackHoleMemoryPositions_updateState,
  }),
  blackHoleSpawnTether,
  Rules.tetherDecision({
    id: "black-hole-network-tether",
    eventKind: Tether,
    match: {id: One("0054")},
    condition: inP3,
    updateState: blackHoleNetworkTether_updateState,
    delayMs: Computed(blackHoleNetworkTether_delayMs),
    task: {cancelOn: endKefkaPhase},
    postRun: preview,
  }),
  bindAbilityDecision({
    id: "black-hole-nothingness",
    eventKind: ActionEffect,
    match: {source: hole, abilityId: One("BAFC")},
    condition: inP3,
    suppressMs: Fixed(1000.0),
    postRun: blackHoleNothingness_postRun,
  }),
  kefkaTeleport,
  bindAbility({
    id: "white-hole-cast-fallback",
    eventKind: StartsUsing,
    match: {source: exdeath, abilityId: One("BD66")},
    condition: inP3,
    postRun: whiteHoleCastFallback_postRun,
  }),
  bindAbility({
    id: "look-upon-me-and-despair",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: Many(["BAEC", "BAED"])},
    alert: authoredAlert("lookUponOutOfMiddle"),
  }),
]
