open EncounterDefinition
module Fight = R12sState
module Model = R12sFleshModel
module Rules = R12sRules
type context = Fight.context
type state = Fight.state

let alphaBondId = "1290"
let bonds = matchEffects([(alphaBondId, Model.Alpha), ("1292", Model.Beta)])
let chains = matchEffects([(Rules.alphaChainId, Model.Alpha), ("1293", Model.Beta)])
let towerHits = matchAbility([("B4B4", #Chain), ("B4B3", #Beta), ("B4B7", #Alpha)])
let coilHit = One("B4B6")
let coilStarts = matchAbility([("B4B8", "E"), ("B4B9", "W"), ("B4BA", "N"), ("B4BB", "S")])
let personalTower = (flesh: Model.fleshState, order) =>
  flesh.towers->Array.get(Model.towerIndex(order))

let fleshBond_condition = Fight.isYou
let fleshBond_updateState = ({event, state}: context) => {
  ...state,
  flesh: {...state.flesh, bond: Null.make(bonds.require(event.effectId))},
}

let fleshAlphaInitial_condition = (context: context) =>
  context.event.durationMs >= 35000.0 && Fight.isYou(context)
let fleshAlphaInitial_delayMs = ({event}: context) => event.durationMs > 37000.0 ? 31000.0 : 26000.0
let fleshAlphaInitial_postRun = ({event, state}: context): decision<state> => {
  let index = event.durationMs > 40000.0 ? 1 : 0
  let direction = state.flesh.towers->Array.get(index)
  let key = "fleshAlphaInitial" ++ Int.toString(index + 3)
  let key = key ++ (Option.isSome(direction) ? "Direction" : "")
  {
    alerts: [
      authoredAlert(key, ~options={values: dict{"direction": direction->Option.getOr("unknown")}}),
    ],
  }
}

let reportOrder = (flesh: Model.fleshState, playerId) =>
  Model.personalOrder(flesh, playerId)->Option.map(order => {
    let num = Model.orderNumber(order)
    let bond = flesh.bond->Null.toOption
    let key = switch bond {
    | Some(bond) => "fleshOrder" ++ Model.bondKey(bond) ++ Int.toString(num)
    | None => "fleshOrder"
    }
    let speechKey = key ++ (Option.isSome(bond) ? "Speech" : "")
    authoredAlert(key, ~options={severity: Info, durationMs: 10000.0, speechKey})->withValues(
      dict{"num": Numeric(Int.toFloat(num))},
    )
  })

type reportState = {reportUntilMs: float}
let fleshOrders_rule = Rules.localEffect({
  id: "flesh-orders",
  eventKind: GainsEffect,
  match: {effectId: Many(Model.orderEffects.keys)},
  initialLocalState: () => {reportUntilMs: 0.0},
  task: {key: _ => "order", policy: KeepPending},
  delayMs: Fixed(500.0),
  updateState: ({event, state, world}: Fight.local<reportState>) =>
    switch (Model.inLineOrder(event.effectId), Fight.actorId(world, event.targetId)) {
    | (Some(order), Some(id)) =>
      let orders = state.flesh.orders->Dict.copy
      orders->Dict.set(id, order)
      {...state, flesh: {...state.flesh, orders}}
    | _ => state
    },
  postRun: ({state, world, localState, nowMs}: Fight.local<reportState>) =>
    if nowMs < localState.reportUntilMs {
      None
    } else {
      switch reportOrder(state.flesh, world.player.id) {
      | Some(alert) => Some({localState: {reportUntilMs: nowMs +. 500.0}, alerts: [alert]})
      | None => Some({diagnostic: InsufficientEvidence})
      }
    },
})

let phagocyteSpotlight_updateState = ({event, state}: context) =>
  switch Fight.point(event.x, event.y)->Option.flatMap(Model.blobTowerPattern) {
  | Some(towers) => {...state, flesh: {...state.flesh, towers}}
  | _ => state
  }
let phagocyteSpotlight_postRun = ({state, world}: context): Rules.result => {
  let flesh = state.flesh
  if flesh.bond->Null.toOption != Some(Model.Alpha) {
    None
  } else {
    let tower =
      Model.personalOrder(flesh, world.player.id)->Option.flatMap(order =>
        personalTower(flesh, order)->Option.map(direction => (order, direction))
      )
    switch tower {
    | None => Some(Rules.insufficient)
    | Some((order, direction)) =>
      let durationMs = switch order {
      | First => 20000.0
      | Second => 25000.0
      | Third | Fourth => 21000.0
      }
      let key = Model.orderNumber(order) > 2 ? "fleshInnerTower" : "fleshOuterTower"
      let values = dict{
        "num": Numeric(Int.toFloat(Model.towerIndex(order) + 1)),
        "direction": Text(direction),
      }
      Some({
        alerts: [authoredAlert(key, ~options={severity: Info, durationMs})->withValues(values)],
      })
    }
  }
}

let cursedCoilStart_updateState = ({event, state}: context) => {
  ...state,
  flesh: {...state.flesh, coilStart: Null.make(coilStarts.require(event.abilityId))},
}
let skinsplitter_updateState = ({state}: context) => {
  ...state,
  flesh: {...state.flesh, splits: state.flesh.splits + 1},
}
let skinsplitter_postRun = ({state}: context) =>
  state.flesh.splits == 7 ? Some(announce("fleshOutOfCoil")) : None

let cellChain_condition = Fight.isDoorboss
let cellChain_postRun = ({event, state, world}: context): Rules.result =>
  switch (Fight.actorId(world, event.sourceId), Fight.actorId(world, event.targetId)) {
  | (Some(source), Some(target)) =>
    let flesh = Model.addChainLink(state.flesh, source, target)
    if flesh === state.flesh {
      None
    } else {
      let next = {...state, flesh}
      let tether = (key, count): decision<state> => {
        let alert =
          authoredAlert(key, ~options=info)->withValues(dict{"num": Numeric(Int.toFloat(count))})
        {state: next, alerts: [alert]}
      }
      switch Model.betaChain(flesh, world.player.id) {
      | NoCall => Some({state: next})
      | Tether(count) => Some(tether("fleshTether", count))
      | Tower(count) => Some(tether("fleshTetherTower", count))
      }
    }
  | _ => Some(Rules.insufficient)
  }

let fleshChains_condition = context => Fight.isDoorboss(context) && Fight.isYou(context)
let fleshChains_postRun = ({event, state, world}: context): decision<state> =>
  switch Model.personalOrder(state.flesh, world.player.id) {
  | None => announce("global.getTowers")
  | Some(order) =>
    let alpha = chains.require(event.effectId) == Model.Alpha
    let direction = alpha ? personalTower(state.flesh, order) : None
    let num = Model.orderNumber(order)
    let suffix = alpha && num < 3 && Option.isSome(direction) ? "Direction" : ""
    let key = "fleshChains" ++ (alpha ? "alpha" : "beta") ++ Int.toString(num) ++ suffix
    let values = dict{
      "exit": Model.coilExit(state.flesh, Some(!alpha))->Option.getOr("unknown"),
      "direction": direction->Option.getOr("unknown"),
    }
    {alerts: [authoredAlert(key, ~options={values: values})]}
  }

let towerFollowup = count =>
  authoredAlert("fleshChainTower")->withValues(dict{"num": Numeric(Int.toFloat(count))})
let fleshTowerFollowup_rule = Instanced.abilityDecision({
  id: "flesh-tower-followup",
  eventKind: ActionEffect,
  match: {abilityId: Many(towerHits.keys)},
  instance: Fight.abilityInstance,
  suppressMs: Computed(
    ({event}: context) => towerHits.require(event.abilityId) == #Chain ? 1000.0 : 0.0,
  ),
  postRun: ({event, state, world}: context): Rules.result => {
    let flesh = state.flesh
    let bond = flesh.bond->Null.toOption
    switch towerHits.require(event.abilityId) {
    | #Chain =>
      switch Model.betaChain(flesh, world.player.id) {
      | Tower(count) => Some({alerts: [towerFollowup(count)]})
      | NoCall | Tether(_) => None
      }
    | #Alpha | #Beta if !world.player.matches(event.targetId) => None
    | #Beta if bond == Some(Model.Beta) =>
      Some(announce(flesh.splits < 5 ? "fleshMiddle" : "fleshOut", ~options=info))
    | #Alpha
      if bond == Some(Model.Alpha) &&
        Model.personalOrder(flesh, world.player.id)->Option.map(Model.orderNumber) ==
          Some(flesh.splits) =>
      Some(announce("fleshMiddle", ~options=info))
    | #Alpha | #Beta => None
    }
  },
})

let rules = [
  bindEffect({
    id: "flesh-bond",
    eventKind: GainsEffect,
    match: {effectId: Many(bonds.keys)},
    condition: fleshBond_condition,
    updateState: fleshBond_updateState,
  }),
  bindEffect({
    id: "flesh-alpha-initial",
    eventKind: GainsEffect,
    match: {effectId: One(alphaBondId)},
    condition: fleshAlphaInitial_condition,
    task: {key: _ => alphaBondId, policy: KeepPending},
    delayMs: Computed(fleshAlphaInitial_delayMs),
    postRun: fleshAlphaInitial_postRun,
  }),
  fleshOrders_rule,
  bindCastExtraDecision({
    id: "phagocyte-spotlight",
    eventKind: StartsUsingExtra,
    match: {id: coilHit},
    suppressMs: Fixed(10000.0),
    delayMs: Fixed(100.0),
    updateState: phagocyteSpotlight_updateState,
    postRun: phagocyteSpotlight_postRun,
  }),
  bindAbility({
    id: "cursed-coil-start",
    eventKind: StartsUsing,
    match: {abilityId: Many(coilStarts.keys), source: "Lindwurm"},
    updateState: cursedCoilStart_updateState,
  }),
  onActionExecution(
    "cursed-coil-draw-in",
    {abilityId: coilHit},
    callout("fleshDrawIn"),
    ~delayMs=3000.0,
    ~suppressMs=10000.0,
  ),
  bindExecutionDecision({
    id: "skinsplitter",
    eventKind: ActionExecution,
    match: {abilityId: One("B4BC")},
    suppressMs: Fixed(1000.0),
    updateState: skinsplitter_updateState,
    postRun: skinsplitter_postRun,
  }),
  bindTetherDecision({
    id: "cell-chain",
    eventKind: Tether,
    match: {id: One("016E")},
    condition: cellChain_condition,
    postRun: cellChain_postRun,
  }),
  bindEffect({
    id: "flesh-chains",
    eventKind: GainsEffect,
    match: {effectId: Many(chains.keys)},
    condition: fleshChains_condition,
    postRun: fleshChains_postRun,
  }),
  fleshTowerFollowup_rule,
]
