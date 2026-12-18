open EncounterDefinition
module Evidence = PositionEvidence
module Compass = CompassGeometry

type move = | @as("spread") Spread | @as("partners") Partners | @as("roleStack") RoleStack
type stackTarget = {id: string, name: string}
type order = {first: move, second: move}
type bonds = {
  round: int,
  spreadDurationMs: Null.t<float>,
  targets: array<stackTarget>,
  order: Null.t<order>,
}
type wing = | @as("tether") Tethered | @as("stack") Stack | @as("web") Web
type state = {
  markerOffset: Null.t<float>,
  wingAssignment: Null.t<wing>,
  meltdownSpread: bool,
  bonds: bonds,
}
type player = {matches: string => bool, isRole: string => bool}
type world = {...Evidence.world, player: player}
type event = {
  abilityId: string,
  effectId: string,
  sourceId: string,
  targetId: string,
  target: string,
  durationMs: float,
  markerId: string,
  y?: Compass.logCoordinate,
}
type context = {state: state, event: event, world: world}

let boss = "Pandæmonium"
let spreadEffect = "DDE"
let partnersEffect = "DDF"
let stackEffect = "E70"
let effectMoves = Map.fromArray([
  (spreadEffect, Spread),
  (partnersEffect, Partners),
  (stackEffect, RoleStack),
])
let hitMoves = matchAbility([("82A2", Spread), ("82A3", Partners), ("87AE", RoleStack)])
let leadTimes = [13000.0, 5000.0, 7000.0, 9000.0]

let newBonds = round => {round, spreadDurationMs: Null.null, targets: [], order: Null.null}
let initialState = () => {
  markerOffset: Null.null,
  wingAssignment: Null.null,
  meltdownSpread: false,
  bonds: newBonds(0),
}

let leadTime = (bonds: bonds) => leadTimes->Array.get(bonds.round - 1)->Option.getOr(5000.0)

let combination = (order: order) =>
  switch (order.first, order.second) {
  | (Spread, Partners) => "spreadThenPartners"
  | (Spread, _) => "spreadThenRoleStack"
  | (Partners, _) => "partnersThenSpread"
  | (RoleStack, _) => "roleStackThenSpread"
  }

let stackNames = targets =>
  switch (targets->Array.get(0), targets->Array.get(1)) {
  | (Some(first), Some(second)) => Some(dict{"player1": first.name, "player2": second.name})
  | _ => None
  }

let startBonds = ({state}: context) => {...state, bonds: newBonds(state.bonds.round + 1)}
let unknownSpreadDuration = ({state}: context) =>
  state.bonds.spreadDurationMs->Null.toOption->Option.isNone
let rememberSpreadDuration = ({state, event}: context) => {
  ...state,
  bonds: {...state.bonds, spreadDurationMs: Null.make(event.durationMs)},
}

let collectStackTarget = (targets: array<stackTarget>, event: event, world: world) =>
  switch world.actor(Some(event.targetId)).id {
  | Some(id)
    if event.target != "" &&
    targets->Array.length < 2 &&
    !(targets->Array.some(target => target.id == id)) =>
    let target: stackTarget = {id, name: event.target}
    targets->Array.concat([target])
  | _ => targets
  }

let planBonds = ({state, event, world}: context): decision<state> => {
  let bonds = state.bonds
  let move = event.effectId == partnersEffect ? Partners : RoleStack
  let targets = move == RoleStack ? collectStackTarget(bonds.targets, event, world) : bonds.targets
  let existing = bonds.order->Null.toOption
  if existing->Option.isSome && targets->Array.length == bonds.targets->Array.length {
    {}
  } else {
    switch bonds.spreadDurationMs->Null.toOption {
    | None => {state: {...state, bonds: {...bonds, targets}}, diagnostic: InsufficientEvidence}
    | Some(spreadDurationMs) =>
      let candidate: order =
        event.durationMs > spreadDurationMs
          ? {first: Spread, second: move}
          : {first: move, second: Spread}
      let order = existing->Option.getOr(candidate)
      let values = stackNames(targets)
      let alerts = if move == RoleStack && values->Option.isNone {
        []
      } else {
        [
          authoredAlert(
            combination(order) ++ "Preview",
            ~options={severity: Info, durationMs: 7000.0, ?values},
          ),
        ]
      }
      {state: {...state, bonds: {...bonds, order: Null.make(order), targets}}, alerts}
    }
  }
}

let firstDelay = ({state, event}: context) =>
  ReactionTiming.remaining(event.durationMs, leadTime(state.bonds))
let effectKey = ({event}: context) => event.effectId

let warnFirst = ({state, event}: context): decision<state> => {
  let bonds = state.bonds
  switch bonds.order->Null.toOption {
  | Some(order) if effectMoves->Map.get(event.effectId) == Some(order.first) =>
    let needsNames = order.first == RoleStack || order.second == RoleStack
    let values = stackNames(bonds.targets)
    let key = combination(order)
    let key = needsNames && values->Option.isNone ? key ++ "Generic" : key
    let durationMs = Math.max(leadTime(bonds) -. 3000.0, 3000.0)
    {alerts: [authoredAlert(key, ~options={durationMs, ?values})]}
  | _ => {}
  }
}

let warnFollowup = ({state, event}: context): decision<state> => {
  let bonds = state.bonds
  switch bonds.order->Null.toOption {
  | None => {}
  | Some(order) =>
    let values = stackNames(bonds.targets)
    let key = switch order.second {
    | Spread => "global.spread"
    | RoleStack => values->Option.isNone ? "roleStackGeneric" : "roleStack"
    | Partners => "partners"
    }
    let alerts =
      hitMoves.get(event.abilityId) == Some(order.first)
        ? [authoredAlert(key, ~options={severity: Info, ?values})]
        : []
    {state: {...state, bonds: {...bonds, order: Null.null}}, alerts}
  }
}

let rules = [
  bindAbility({
    id: "bonds-start",
    eventKind: StartsUsing,
    match: {abilityId: One("82A1"), source: boss},
    updateState: startBonds,
  }),
  bindEffect({
    id: "bonds-spread-timer",
    eventKind: GainsEffect,
    match: {effectId: One("DDE")},
    condition: unknownSpreadDuration,
    updateState: rememberSpreadDuration,
  }),
  bindEffect({
    id: "bonds-plan",
    eventKind: GainsEffect,
    match: {effectId: Many([partnersEffect, stackEffect])},
    postRun: planBonds,
  }),
  bindEffect({
    id: "bonds-first",
    eventKind: GainsEffect,
    match: {effectId: Many([spreadEffect, partnersEffect, stackEffect])},
    delayMs: Computed(firstDelay),
    task: {key: effectKey, policy: KeepPending, cancelOn: {triggerId: One("bonds-start")}},
    postRun: warnFirst,
  }),
  bindAbility({
    id: "bonds-followup",
    eventKind: ActionEffect,
    match: {abilityId: Many(hitMoves.keys), source: boss},
    postRun: warnFollowup,
  }),
]
