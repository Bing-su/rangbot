open EncounterDefinition
module Fight = SouthHornState
module Input = CombatContext
module Rules = SouthHornRules
module Query = PositionQueryFields
type context = Fight.context
type state = Fight.state
let ageMs = 750.0

let observedY = (world: Input.world, id) =>
  ActorPositionEvidence.available(world.actorPosition, id, ageMs)->Option.map(position =>
    position.y
  )
let bridgeOf = (world: Input.world, query, id): option<Fight.bridge> =>
  id->Option.flatMap(id => {
    let actor = world.actor(Some(id))
    let queried =
      query
      ->Query.positions
      ->Option.flatMap(positions =>
        positions
        ->Array.find(sample => actor.matches(sample.actorId))
        ->Option.map(sample => sample.y)
      )
    switch queried->Option.orElse(observedY(world, id)) {
    | Some(y) if y != 315.0 => Some(y < 315.0 ? Fight.North : Fight.South)
    | _ => None
    }
  })
let requestPositions = (world: Input.world, ids) => {
  let actorIds =
    ids->Array.filterMap(id => world.actor(id).id)->Set.fromArray->Set.values->Array.fromIterator
  actorIds->Array.length > 0 && !(actorIds->Array.every(id => Option.isSome(observedY(world, id))))
    ? Some(Query.actors({actorIds, maxAgeMs: ageMs, timeoutMs: ageMs}))
    : None
}
let tank = (world: Input.world) => world.player.isRole("tank")

let prongedPassageSeal_updateState = ({state}: context) => {
  ...state,
  bridgeIdols: Fight.emptyIdols(),
}
let prongedBhootInterrupt_condition = ({world}: context) => world.player.hasCapability("silence")
let prongedBhootInterrupt_request = ({event, world}: context) =>
  requestPositions(world, [Some(event.sourceId), tank(world) ? world.player.id : None])
let prongedBhootInterrupt_postRun = ({event, world, query}: context): Rules.result =>
  switch bridgeOf(world, query, Some(event.sourceId)) {
  | None => Some(Rules.insufficient)
  | Some(bridge) if tank(world) =>
    Some(bridge) == bridgeOf(world, query, world.player.id)
      ? Some({alerts: [authoredAlert("interruptBhoot", ~options={severity: Alarm})]})
      : None
  | Some(bridge) => Some(Rules.infoAlert("interruptBhoot." ++ Fight.bridgeKey(bridge)))
  }

let bothPositions = ({event, world}: context) =>
  requestPositions(world, [Some(event.sourceId), world.player.id])
let prongedArcaneSpearFirst_request = bothPositions
let prongedArcaneSpearFirst_postRun = ({event, world, query}: context): Rules.result =>
  switch (bridgeOf(world, query, Some(event.sourceId)), bridgeOf(world, query, world.player.id)) {
  | (Some(trap), Some(player)) => trap == player ? Some(Rules.alert("arcaneSpearCharge")) : None
  | _ => Some(Rules.insufficient)
  }

let prongedDenseDarkness_request = ({event, world}: context) =>
  requestPositions(world, [Some(event.sourceId)])
let prongedDenseDarkness_postRun = ({event, world, query}: context): decision<state> =>
  switch bridgeOf(world, query, Some(event.sourceId)) {
  | None => Rules.insufficient
  | Some(bridge) => Rules.infoAlert("denseDarkness." ++ Fight.bridgeKey(bridge))
  }

let phantomCanFreeze = ({world}: context) =>
  Fight.phantomJob(world)->Option.mapOr(true, job =>
    (job.effectId == "110B" && job.level >= 2.0) ||
    job.effectId == "12C5" && job.level >= 1.0 ||
    (job.effectId == "14D7" && job.level >= 2.0)
  )
let prongedAncientAero_request = bothPositions
let prongedAncientAero_postRun = ({event, state, world, query}: context): Rules.result => {
  let id = world.actor(Some(event.sourceId)).id
  switch (id, bridgeOf(world, query, id), bridgeOf(world, query, world.player.id)) {
  | (Some(id), Some(bridge), Some(player)) =>
    let idols = state.bridgeIdols
    let casting = bridge == North ? idols.north : idols.south
    if bridge != player || casting->Array.length >= 6 || casting->Array.includes(id) {
      None
    } else {
      let casters = casting->Array.concat([id])
      let bridgeIdols = bridge == North ? {...idols, north: casters} : {...idols, south: casters}
      Some({
        state: {...state, bridgeIdols},
        alerts: casters->Array.length == 6
          ? [authoredAlert("romeosBallad", ~options=Rules.info)]
          : [],
      })
    }
  | _ => Some(Rules.insufficient)
  }
}

let prongedCloseOrFar_request = ({world}: context) => requestPositions(world, [world.player.id])
let prongedCloseOrFar_postRun = ({event, world, query}: context): decision<state> => {
  let apart = event.abilityId == "A620"
  let key = "detonate." ++ (apart ? "apart" : "together")
  switch bridgeOf(world, query, world.player.id) {
  | None => Rules.infoAlert(key)
  | Some(bridge) =>
    let row = (bridge == North) == apart ? "top" : "bottom"
    {alerts: [authoredAlert(key ++ "." ++ row, ~options={severity: tank(world) ? Alert : Info})]}
  }
}
let prongedBombshellDrop_postRun = ({world}: context) =>
  Rules.alert(tank(world) ? "bombshellPull" : "bombshellKill")
let prongedPunishingPounce = Rules.phaseMarker({
  id: "pronged-punishing-pounce",
  eventKind: HeadMarker,
  match: {
    markerId: One("0064"),
    phase: Many(["pronged-passage/opening", "pronged-passage/twins", "pronged-passage/rotation"]),
  },
  request: (context: context) =>
    Fight.you(context)
      ? None
      : requestPositions(context.world, [Some(context.event.targetId), context.world.player.id]),
  postRun: (context: context) => {
    let {event, world, query} = context
    let target = bridgeOf(world, query, Some(event.targetId))
    let player = bridgeOf(world, query, world.player.id)
    if !Fight.you(context) && (Option.isNone(target) || target != player) {
      None
    } else {
      Some({
        alerts: [
          authoredAlert(
            "global.stackOnPlayer",
            ~options={severity: Info, values: dict{"player": event.target}},
          ),
        ],
      })
    }
  },
})

let rules = [
  bindSystemLog({
    id: "pronged-passage-seal",
    eventKind: SystemLogMessage,
    match: {id: One("7DC"), param1: One("1454")},
    updateState: prongedPassageSeal_updateState,
  }),
  Rules.castDecision({
    id: "pronged-bhoot-interrupt",
    eventKind: StartsUsing,
    match: {abilityId: One("A903"), source: "Tower Bhoot"},
    condition: prongedBhootInterrupt_condition,
    request: prongedBhootInterrupt_request,
    postRun: prongedBhootInterrupt_postRun,
  }),
  Rules.castDecision({
    id: "pronged-arcane-spear-first",
    eventKind: StartsUsing,
    match: {abilityId: One("A441"), source: "Trap"},
    suppressMs: Fixed(1000.0),
    request: prongedArcaneSpearFirst_request,
    postRun: prongedArcaneSpearFirst_postRun,
  }),
  bindPositionCast({
    id: "pronged-dense-darkness",
    eventKind: StartsUsing,
    match: {abilityId: One("A3A8"), source: "Tower Abyss"},
    request: prongedDenseDarkness_request,
    postRun: prongedDenseDarkness_postRun,
  }),
  Rules.castDecision({
    id: "pronged-ancient-aero",
    eventKind: StartsUsing,
    match: {abilityId: One("A61F"), source: "Tower Idol"},
    condition: phantomCanFreeze,
    request: prongedAncientAero_request,
    postRun: prongedAncientAero_postRun,
  }),
  bindPositionCast({
    id: "pronged-close-or-far",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A620", "A622"]), source: "Tower Progenitrix"},
    request: prongedCloseOrFar_request,
    postRun: prongedCloseOrFar_postRun,
  }),
  bindAbility({
    id: "pronged-arcane-spear-last",
    eventKind: StartsUsing,
    match: {abilityId: One("A6F4"), source: "Trap"},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("arcaneSpearCharge"),
  }),
  bindAbilitySources({
    id: "pronged-bombshell-drop",
    eventKind: StartsUsing,
    match: {
      abilityId: Many(["A626", "A627"]),
      sources: Many(["Tower Progenitrix", "Tower Progenitor"]),
    },
    suppressMs: Fixed(1000.0),
    postRun: prongedBombshellDrop_postRun,
  }),
  prongedPunishingPounce,
]
