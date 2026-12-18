open EncounterDefinition
open HegemoneSavageState

type event = {
  abilityId: string,
  castTimeMs: float,
  targetId: string,
  effectId: string,
  durationMs: float,
  markerId: string,
}
type player = {matches: string => bool}
type world = {player: player}
type context = {state: state, event: event, world: world}

@val @scope("Number") external parseInt: (string, int) => float = "parseInt"

let cellsDurations = [8600.0, 10600.0, 12500.0, 14400.0, 16400.0, 18300.0, 20200.0, 22200.0]
let exchangeMarkers = Map.fromArray([
  (0x0163, "global.stackOnYou"),
  (0x0167, "global.stackOnYou"),
  (0x0169, "global.stackOnYou"),
  (0x0164, "spreadCorner"),
  (0x0165, "spreadCorner"),
  (0x016a, "spreadCorner"),
  (0x0166, "stackDonut"),
  (0x0168, "stackDonut"),
  (0x016e, "stackDonut"),
])
let info = {severity: Info}

let personal = ({event, world}: context) => world.player.matches(event.targetId)
let baitOrder = durationMs =>
  if durationMs <= 8000.0 {
    2
  } else if durationMs <= 12000.0 {
    3
  } else if durationMs <= 16000.0 {
    4
  } else {
    1
  }

let marker = ({state, event, world}: context): decision<state> => {
  let number = parseInt(event.markerId, 16)
  let markerOffset = state.markerOffset->Null.toOption->Option.getOr(number -. Int.toFloat(0x013e))
  let next = {...state, markerOffset: Null.make(markerOffset)}
  if !world.player.matches(event.targetId) {
    {state: next}
  } else {
    let corrected = number -. markerOffset
    if corrected->Float.isFinite {
      let marker = Float.toInt(corrected)
      let cell = marker - 0x004f
      let alerts = switch cellsDurations->Array.get(cell) {
      | Some(durationMs) => [
          authoredAlert("cellNumber", ~options={durationMs: durationMs})->withValues(
            dict{"num": Numeric(Int.toFloat(cell + 1))},
          ),
        ]
      | None =>
        switch exchangeMarkers->Map.get(marker) {
        | Some(exchange) => [authoredAlert(exchange, ~options=info)]
        | None => []
        }
      }
      {state: next, alerts}
    } else {
      {state: next, alerts: []}
    }
  }
}

let choros = ({event, state}: context): decision<state> => {
  let frontBack = event.abilityId == "7883"
  let tile = frontBack ? state.frontBackTile : state.sideTile
  switch tile->Null.toOption {
  | Some(tile) if state.poly == 5 =>
    let key = frontBack ? "frontBackTile" : "sidesTile"
    {alerts: [authoredAlert(key, ~options={values: dict{"tile": tile}})]}
  | _ =>
    let key = frontBack ? "frontBack" : "global.sides"
    {alerts: [authoredAlert(key)]}
  }
}

let spheres = ({state, world}: context): decision<state> => {
  let spread = state.darkSpheres->Array.some(id => world.player.matches(id))
  let alert = switch state.cachexiaSafeSide->Null.toOption {
  | None => authoredAlert(spread ? "global.spread" : "global.stackMarker")
  | Some(side) =>
    authoredAlert(
      spread ? "sphereSpread" : "sphereStack",
      ~options={values: dict{"side": sideLabel(side)}},
    )
  }
  {state: {...state, darkSpheres: []}, alerts: [alert]}
}

let firstExocleaver = ({state}: context) => !state.exocleaverSeen
let rememberExocleaver = ({state}: context) => {...state, exocleaverSeen: true}
let polyGroups = ({state}: context) => state.poly == 3

let countCells = ({state}: context): decision<state> => {
  let cellCount = state.cellCount + 1
  let alert =
    silentAlert("cellCounter", {severity: Info, durationMs: 1500.0})->withValues(
      dict{"num": Numeric(Int.toFloat(cellCount))},
    )
  {state: {...state, cellCount}, alerts: [alert]}
}

let resetCachexia = ({state}: context) => {
  ...state,
  cachexiaSafeSide: Null.null,
  predationSide: Null.null,
  predationDurationMs: Null.null,
  predationCount: 0,
}

let rememberSide = ({state, event}: context) => {
  ...state,
  predationSide: Null.make(event.effectId == "CF7" ? LeftSide : RightSide),
}

let rememberBait = ({state, event}: context) => {
  ...state,
  predationDurationMs: Null.make(event.durationMs),
  predationCount: 0,
}

let warnBait = ({state, event}: context): decision<state> =>
  switch state.predationSide->Null.toOption {
  | None => {diagnostic: InsufficientEvidence}
  | Some(side) =>
    let durationMs =
      event.durationMs > 16000.0 ? event.durationMs -. 3800.0 : event.durationMs +. 12300.0
    let alert = authoredAlert("baitOrder", ~options={severity: Info, durationMs})->withValues(
      dict{
        "side": Text(sideLabel(side)),
        "num": Numeric(Int.toFloat(baitOrder(event.durationMs))),
      },
    )
    {alerts: [alert]}
  }

let firstBait = ({state}: context) =>
  state.predationDurationMs->Null.toOption->Option.getOr(0.0) > 16000.0
let castLead = ({event}: context) => ReactionTiming.remaining(event.castTimeMs, 4000.0)

let nextBait = ({state}: context): decision<state> => {
  let predationCount = state.predationCount + 1
  let num = state.predationDurationMs->Null.toOption->Option.mapOr(0, baitOrder)
  let alerts =
    num == predationCount + 1
      ? [authoredAlert("inBait." ++ Int.toString(num), ~options={durationMs: 4000.0})]
      : []
  {state: {...state, predationCount}, alerts}
}

let leaveBait = (context: context) =>
  context.state.predationDurationMs
  ->Null.toOption
  ->Option.mapOr(false, delay => delay <= 12000.0 && personal(context))

let pteraOutsideCachexia = ({state}: context) => state.poly != 6
let warnPredationSide = ({state}: context): decision<state> =>
  switch state.predationSide->Null.toOption {
  | None => {diagnostic: InsufficientEvidence}
  | Some(side) => {
      alerts: [
        authoredAlert("predationSide", ~options={...info, values: dict{"side": sideLabel(side)}}),
      ],
    }
  }

let transmission = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.effectId == "D48" ? "laterFront" : "laterRear", ~options=info)],
}

let transmissionLead = ({event}: context) => ReactionTiming.remaining(event.durationMs, 3000.0)
let transmissionReminder = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.effectId == "D48" ? "frontCleave" : "rearCleave", ~options=info)],
}

let rememberSphere = ({state, event}: context) => {
  ...state,
  darkSpheres: state.darkSpheres->Array.concat([event.targetId]),
}

let rules = [
  onCast("raidwide", {abilityId: One("7860"), source}, aoe()),
  onCast("chelic-synergy", {abilityId: One("788A"), source}, sharedTankBuster()),
  onCast("synergy", {abilityId: One("7887"), source}, callout("splitBusters")),
  bindAbility({
    id: "exocleaver-groups",
    eventKind: StartsUsing,
    match: {abilityId: Many(["7869", "786B"]), source},
    condition: firstExocleaver,
    updateState: rememberExocleaver,
    alert: authoredAlert("global.healerGroups"),
  }),
  bindAbility({
    id: "exocleaver-move",
    eventKind: ActionEffect,
    match: {abilityId: Many(["7869", "786B"]), source},
    suppressMs: Fixed(4000.0),
    response: moveAway(),
  }),
  bindAbility({
    id: "polyominoid-groups",
    eventKind: StartsUsing,
    match: {abilityId: One("7892"), source},
    condition: polyGroups,
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("global.healerGroups"),
  }),
  bindAbility({
    id: "choros-ixou",
    eventKind: StartsUsing,
    match: {abilityId: Many(["7883", "7881"]), source},
    postRun: choros,
  }),
  bindMarkerObserver({
    id: "marker-assignments",
    eventKind: HeadMarker,
    postRun: marker,
  }),
  bindAbility({
    id: "pathogenic-cells-counter",
    eventKind: ActionEffect,
    match: {abilityId: One("7865"), source},
    suppressMs: Fixed(1000.0),
    postRun: countCells,
  }),
  onCast("dark-dome-bait", {abilityId: One("788B"), source}, callout("baitCircles")),
  bindAbility({
    id: "dark-dome-move",
    eventKind: ActionEffect,
    match: {abilityId: One("788B"), source},
    suppressMs: Fixed(1000.0),
    response: moveAway(),
  }),
  bindExecution({
    id: "cachexia-start",
    eventKind: ActionExecution,
    match: {abilityId: One("7876"), source},
    updateState: resetCachexia,
  }),
  bindEffect({
    id: "predation-side",
    eventKind: GainsEffect,
    match: {effectId: Many(["CF7", "CF8"])},
    condition: personal,
    updateState: rememberSide,
  }),
  bindEffect({
    id: "predation-bait-order",
    eventKind: GainsEffect,
    match: {effectId: One("CF9")},
    condition: personal,
    updateState: rememberBait,
    delayMs: Fixed(100.0),
    task: {policy: ReplacePending},
    postRun: warnBait,
  }),
  bindAbility({
    id: "predation-first-in",
    eventKind: StartsUsing,
    match: {abilityId: One("7878"), source},
    condition: firstBait,
    delayMs: Computed(castLead),
    alert: authoredAlert("inBait.1", ~options={severity: Info}),
  }),
  bindExecution({
    id: "predation-next-in",
    eventKind: ActionExecution,
    match: {abilityId: Many(["787A", "787B"]), source},
    suppressMs: Fixed(1000.0),
    postRun: nextBait,
  }),
  bindAbility({
    id: "predation-out",
    eventKind: ActionEffect,
    match: {abilityId: Many(["787A", "787B"]), source},
    condition: leaveBait,
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("out", ~options={severity: Info}),
  }),
  bindAbility({
    id: "ptera-ixou",
    eventKind: StartsUsing,
    match: {abilityId: One("787C"), source},
    condition: pteraOutsideCachexia,
    postRun: warnPredationSide,
  }),
  bindEffect({
    id: "transmission-instant",
    eventKind: GainsEffect,
    match: {effectId: Many(["D48", "CF3"])},
    condition: personal,
    postRun: transmission,
  }),
  bindEffect({
    id: "transmission-reminder",
    eventKind: GainsEffect,
    match: {effectId: Many(["D48", "CF3"])},
    condition: personal,
    delayMs: Computed(transmissionLead),
    task: {policy: ReplacePending},
    postRun: transmissionReminder,
  }),
  bindAbility({
    id: "collect-dark-sphere",
    eventKind: StartsUsing,
    match: {abilityId: One("7880"), source},
    updateState: rememberSphere,
  }),
  bindAbility({
    id: "dark-sphere",
    eventKind: StartsUsing,
    match: {abilityId: One("7880"), source},
    delayMs: Fixed(500.0),
    suppressMs: Fixed(1000.0),
    postRun: spheres,
  }),
]->Array.concat(HegemoneSavageTiles.rules)

let encounter = define({
  id: "ew-raid-p6s",
  zoneId: Zone("43C"),
  initialState,
  triggers: rules,
})
