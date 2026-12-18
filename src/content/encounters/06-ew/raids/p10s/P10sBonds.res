open EncounterDefinition
module Evidence = PositionEvidence
module Compass = CompassGeometry

type move = | @as("spread") Spread | @as("partners") Partners | @as("roleStack") RoleStack
type stackTarget = {id: string, name: string}
type order = {first: move, second: move}
type grouping = {move: move, durationMs: float}
type bonds = {
  round: int,
  spreadDurationMs: Null.t<float>,
  grouping: Null.t<grouping>,
  targets: array<stackTarget>,
  resolved: bool,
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

let newBonds = round => {
  round,
  grouping: Null.null,
  spreadDurationMs: Null.null,
  targets: [],
  resolved: false,
}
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

let stackNames = (targets: array<stackTarget>) =>
  switch (targets->Array.get(0), targets->Array.get(1)) {
  | (Some(first), Some(second)) => Some(dict{"player1": first.name, "player2": second.name})
  | _ => None
  }

let startBonds = ({state}: context) => {...state, bonds: newBonds(state.bonds.round + 1)}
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

// Status rows can arrive in either order. The first receipt for each move
// owns its deadline, even when several players receive the same effect.
let observeMove = (bonds: bonds, event: event, world) =>
  if event.effectId == spreadEffect {
    if bonds.spreadDurationMs == Null.null {
      {...bonds, spreadDurationMs: Null.make(event.durationMs)}
    } else {
      bonds
    }
  } else {
    let move = event.effectId == partnersEffect ? Partners : RoleStack
    let targets =
      move == RoleStack ? collectStackTarget(bonds.targets, event, world) : bonds.targets
    let grouping = bonds.grouping->Null.toOption->Option.getOr({move, durationMs: event.durationMs})
    {...bonds, grouping: Null.make(grouping), targets}
  }

let plannedOrder = (bonds: bonds): option<order> =>
  switch (bonds.spreadDurationMs->Null.toOption, bonds.grouping->Null.toOption) {
  | (Some(spread), Some({move, durationMs})) if !bonds.resolved =>
    Some(durationMs > spread ? {first: Spread, second: move} : {first: move, second: Spread})
  | _ => None
  }

let needsNames = (order: order) => order.first == RoleStack || order.second == RoleStack

let previewOrder = (bonds: bonds) =>
  switch plannedOrder(bonds) {
  | Some(order) if needsNames(order) && bonds.targets->Array.length < 2 => None
  | order => order
  }

let activeRound = ({state}: context) => !state.bonds.resolved

let planBonds = ({state, event, world}: context): decision<state> => {
  let bonds = observeMove(state.bonds, event, world)
  let next = {...state, bonds}
  switch (previewOrder(state.bonds), previewOrder(bonds)) {
  | (None, Some(order)) =>
    let values = stackNames(bonds.targets)
    let preview = authoredAlert(
      combination(order) ++ "Preview",
      ~options={severity: Info, durationMs: 7000.0, ?values},
    )
    {state: next, alerts: [preview]}
  | _ => {state: next}
  }
}

let firstDelay = ({state, event}: context) =>
  ReactionTiming.remaining(event.durationMs, leadTime(state.bonds))
let effectKey = ({event}: context) => event.effectId

let warnFirst = ({state, event}: context): decision<state> => {
  let bonds = state.bonds
  switch plannedOrder(bonds) {
  | None if !bonds.resolved => {diagnostic: InsufficientEvidence}
  | Some(order) if effectMoves->Map.get(event.effectId) == Some(order.first) =>
    let values = stackNames(bonds.targets)
    let key = combination(order)
    let key = needsNames(order) && values->Option.isNone ? key ++ "Generic" : key
    let durationMs = Math.max(leadTime(bonds) -. 3000.0, 3000.0)
    {alerts: [authoredAlert(key, ~options={durationMs, ?values})]}
  | _ => {}
  }
}

let warnFollowup = ({state, event}: context): decision<state> => {
  let bonds = state.bonds
  let next = {...state, bonds: {...bonds, resolved: true}}
  switch plannedOrder(bonds) {
  | None => {state: next}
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
    {state: next, alerts}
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
    id: "bonds-plan",
    eventKind: GainsEffect,
    match: {effectId: Many([spreadEffect, partnersEffect, stackEffect])},
    condition: activeRound,
    postRun: planBonds,
  }),
  bindEffect({
    id: "bonds-first",
    eventKind: GainsEffect,
    match: {effectId: Many([spreadEffect, partnersEffect, stackEffect])},
    condition: activeRound,
    delayMs: Computed(firstDelay),
    task: {key: effectKey, policy: KeepPending, cancelOn: {triggerId: One("bonds-start")}},
    postRun: warnFirst,
  }),
  bindExecution({
    id: "bonds-followup",
    eventKind: ActionExecution,
    match: {abilityId: Many(hitMoves.keys), source: boss},
    postRun: warnFollowup,
  }),
]
