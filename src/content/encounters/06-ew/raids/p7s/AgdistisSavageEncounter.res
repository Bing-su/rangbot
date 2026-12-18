open EncounterDefinition
open AgdistisSavageState

type event = {effectId: string, durationMs: float, markerId: string, targetId: string}
type player = {matches: string => bool}
type world = {player: player}
type context = {state: state, event: event, world: world, nowMs: float}

@val @scope("Number") external parseInt: (string, int) => float = "parseInt"

let spreadEffects = ["CEE", "D3F", "D40", "D41"]
let purgationEffects = spreadEffects->Array.concat(["CEF", "D42", "D43", "D44"])
let firstMarker = Int.toFloat(0x013e)
let reminderMarker = Int.toFloat(0x00a6)
// Holy III and Aero III land together every fifteen seconds during Purgation.
let purgationImpactGroupMs = 1000.0
let purgationCutoffs = [11000.0, 26000.0, 41000.0, 56000.0]
let info = {severity: Info}

let markerOffset = ({event}: context) => parseInt(event.markerId, 16) -. firstMarker
let correctedMarker = (context: context) =>
  parseInt(context.event.markerId, 16) -.
  context.state.markerOffset->Null.toOption->Option.getOr(markerOffset(context))

let unknownOffset = ({state}: context) => state.markerOffset->Null.toOption->Option.isNone
let rememberOffset = (context: context) => {
  ...context.state,
  markerOffset: Null.make(markerOffset(context)),
}

let firstGroup = context => correctedMarker(context) == firstMarker
let hasReminder = context => correctedMarker(context) == reminderMarker
let personal = ({event, world}: context) => world.player.matches(event.targetId)

let warnPurgation = effect => authoredAlert("purgation." ++ purgationLabel(effect), ~options=info)

let markerReminder = ({state}: context): decision<state> =>
  if state.inPurgation {
    // Each completed Holy III can advance past a reminder marker we missed.
    let index = Math.Int.max(state.purgationIndex, state.purgationResolved)
    let effect = state.purgation->Array.get(index)->Option.flatMap(Null.toOption)
    let alerts = effect->Option.mapOr([], effect => [warnPurgation(effect)])
    {state: {...state, purgationIndex: index + 1}, alerts}
  } else {
    switch state.bonds->Null.toOption {
    | None => {}
    | Some(bonds) =>
      let next = bonds == Stack ? Spread : Stack
      {state: {...state, bonds: Null.make(next)}, alerts: [warnPurgation(bonds)]}
    }
  }

let countRoots = ({state}: context): decision<state> => {
  let roots = Math.Int.min(state.roots + 1, 3)
  let key = roots == 2 ? "groupPlatforms" : "baitSoon"
  let alerts = roots == 1 ? [] : [authoredAlert(key, ~options=info)]
  {state: {...state, roots}, alerts}
}

let warnBonds = ({state, event}: context): decision<state> => {
  let bonds = event.effectId == "CEC" ? Spread : Stack
  let key = event.durationMs > 9000.0 ? "global.stackThenSpread" : "global.spreadThenStack"
  {
    state: {...state, bonds: Null.make(bonds)},
    alerts: [authoredAlert(key, ~options={severity: Info, durationMs: 20000.0})],
  }
}

let collectPurgation = (context: context) => {
  let {state, event} = context
  let next = {
    ...state,
    inPurgation: true,
    purgationIndex: state.inPurgation ? state.purgationIndex : 0,
  }
  let slot = purgationCutoffs->Array.findIndex(limit => event.durationMs < limit)
  if !personal(context) || slot < 0 {
    next
  } else {
    let purgation = state.purgation->Array.copy
    let effect = spreadEffects->Array.includes(event.effectId) ? Spread : Stack
    purgation->Array.set(slot, Null.make(effect))
    {...next, purgation}
  }
}

let warnOrder = ({state}: context): decision<state> =>
  if state.purgation->Array.every(effect => effect->Null.toOption->Option.isNone) {
    {diagnostic: InsufficientEvidence}
  } else {
    let effectAt = index =>
      state.purgation
      ->Array.get(index)
      ->Option.flatMap(Null.toOption)
      ->Option.mapOr("unknown", purgationLabel)
    {
      alerts: [
        authoredAlert(
          "purgationOrder",
          ~options={
            severity: Info,
            durationMs: 55000.0,
            values: dict{
              "first": effectAt(0),
              "second": effectAt(1),
              "third": effectAt(2),
              "fourth": effectAt(3),
            },
          },
        ),
      ],
    }
  }

let remainingPurgation = ({state}: context) =>
  state.inPurgation && state.purgationResolved < state.purgation->Array.length

let resolvePurgation = ({state, nowMs}: context) => {
  let sameRound =
    state.purgationResolvedAtMs
    ->Null.toOption
    ->Option.mapOr(false, elapsed => nowMs -. elapsed < purgationImpactGroupMs)
  if sameRound {
    state
  } else {
    {
      ...state,
      purgationResolved: state.purgationResolved + 1,
      purgationResolvedAtMs: Null.make(nowMs),
    }
  }
}

let rules = [
  bindMarkerObserver({
    id: "headmarker-offset",
    eventKind: HeadMarker,
    condition: unknownOffset,
    updateState: rememberOffset,
  }),
  bindMarkerObserver({
    id: "holy-three-groups",
    eventKind: HeadMarker,
    condition: firstGroup,
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("global.healerGroups", ~options={severity: Info}),
  }),
  onCast("condensed-aero", {abilityId: One("7836"), source}, sharedTankBuster()),
  onCast("dispersed-aero", {abilityId: One("7835"), source}, callout("splitBusters")),
  onCast("bough-left", {abilityId: One("7824"), source}, goLeft()),
  onCast("bough-right", {abilityId: One("7823"), source}, goRight()),
  bindAbility({
    id: "roots",
    eventKind: StartsUsing,
    match: {abilityId: One("780E"), source},
    postRun: countRoots,
  }),
  onCast("aero-knockback", {abilityId: One("7A0B"), source}, knockback()),
  bindTether({
    id: "stymphalide-knockback",
    eventKind: Tether,
    match: {id: One("0011"), source: "Immature Stymphalide"},
    delayMs: Fixed(4000.0),
    suppressMs: Fixed(1000.0),
    response: knockback(),
  }),
  onCast(
    "spark-of-life",
    {abilityId: One("7839"), source},
    callout("global.bleedAoe", ~options={severity: Info}),
  ),
  bindEffect({
    id: "inviolate-bonds",
    eventKind: GainsEffect,
    match: {effectId: Many(["CEC", "D45"])},
    condition: personal,
    postRun: warnBonds,
  }),
  bindEffect({
    id: "inviolate-purgation-collect",
    eventKind: GainsEffect,
    match: {effectId: Many(purgationEffects)},
    updateState: collectPurgation,
  }),
  bindEffect({
    id: "inviolate-purgation-order",
    eventKind: GainsEffect,
    match: {effectId: Many(purgationEffects)},
    delayMs: Fixed(500.0),
    suppressMs: Fixed(10000.0),
    postRun: warnOrder,
  }),
  bindExecution({
    id: "purgation-resolution",
    eventKind: ActionExecution,
    match: {abilityId: Many(["781B", "781C"]), source},
    condition: remainingPurgation,
    updateState: resolvePurgation,
  }),
  bindMarkerObserver({
    id: "inviolate-reminders",
    eventKind: HeadMarker,
    suppressMs: Fixed(1000.0),
    condition: hasReminder,
    postRun: markerReminder,
  }),
  bindAbility({
    id: "light-of-life",
    eventKind: StartsUsing,
    match: {abilityId: One("78E2"), source},
    delayMs: Fixed(21000.0),
    alert: authoredAlert("bigMiddle"),
  }),
]->Array.concat(AgdistisSavageFruit.rules)

let encounter = define({
  id: "ew-raid-p7s",
  zoneId: Zone("43E"),
  initialState,
  triggers: rules,
})
