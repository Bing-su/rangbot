open EncounterDefinition
module Compass = CompassGeometry

type orb = {dir: string, order: Null.t<int>}
type limitCut = {
  chimeric: bool,
  number: Null.t<int>,
  players: array<string>,
  orbs: dict<orb>,
  dashIndex: int,
  towerIndex: int,
  scrambleAction: Null.t<string>,
}
type dualspell = | @as("partners") Partners | @as("protean") Protean
type facing = | @as("front") Front | @as("rear") Rear
type state = {
  offset: Null.t<float>,
  busterOnYou: bool,
  dualspell: Null.t<dualspell>,
  combination: Null.t<facing>,
  limitCut: limitCut,
}
type event = {
  ...ActionExecutions.fields,
  id: string,
  targetId: string,
  markerId: string,
  x?: Compass.logCoordinate,
  y?: Compass.logCoordinate,
}
type player = {matches: string => bool, isRole: string => bool, isJob: string => bool}
type actor = {id: option<string>}
type world = {actor: string => actor, player: player}
type context = {state: state, event: event, world: world}
type dashCapture = {message: Null.t<string>}
type dashContext = {...context, capture: dashCapture}
type assignment = {dash: int, soak: int}

let direction8 = CompassGeometry.direction8
let rotate8 = CompassGeometry.rotate8
@val @scope("Number") external parseInt: (string, int) => float = "parseInt"
external executionFields: event => ActionExecutions.fields = "%identity"

let boss = "Kokytos"
let firstMarker = Int.toFloat(0x01d4)
let stages = [{dash: 2, soak: 6}, {dash: 4, soak: 8}, {dash: 6, soak: 2}, {dash: 8, soak: 4}]
let firstAssignments = Map.fromArray([
  (2, "firstDash"),
  (4, "secondDash"),
  (6, "firstTower"),
  (8, "secondTower"),
])
let info = {severity: Info}

let newLimitCut = chimeric => {
  chimeric,
  number: Null.null,
  players: [],
  orbs: Dict.make(),
  dashIndex: 0,
  towerIndex: 0,
  scrambleAction: Null.null,
}
let initialState = () => {
  offset: Null.null,
  busterOnYou: false,
  dualspell: Null.null,
  combination: Null.null,
  limitCut: newLimitCut(false),
}

let markerNumber = (state: state, raw) =>
  parseInt(raw, 16) -. state.offset->Null.toOption->Option.getOr(0.0)

let assignmentNumber = (state, raw) => {
  let number = markerNumber(state, raw) -. Int.toFloat(0x004e)
  number >= 1.0 && number <= 8.0 ? Some(Float.toInt(number)) : None
}

let dashCall = (number, dashIndex) =>
  switch (number->Null.toOption, stages->Array.get(dashIndex)) {
  | (Some(number), Some(stage)) if stage.dash == number => Some("baitDash")
  | (Some(number), Some(stage)) if stage.soak == number => Some("soakTower")
  | _ => None
  }

let notChimeric = ({state}: context) => !state.limitCut.chimeric

let advanceDash = ({state}: dashContext) => {
  ...state,
  limitCut: {...state.limitCut, dashIndex: state.limitCut.dashIndex + 1},
}

let captureDash = ({state}: dashContext): dashCapture => {
  message: dashCall(state.limitCut.number, state.limitCut.dashIndex)->Null.fromOption,
}
let dashDelay = ({capture}: dashContext) =>
  capture.message->Null.toOption == Some("soakTower") ? 1000.0 : 0.0
let dashAlerts = message => message->Option.mapOr([], key => [authoredAlert(key)])
let warnDash = ({capture}: dashContext): decision<state> => {
  alerts: dashAlerts(capture.message->Null.toOption),
}

let nextDash = bindPositionExecution({
  id: "next-dash",
  eventKind: ActionExecution,
  match: {abilityId: One("8180"), source: boss},
  condition: ({state}: dashContext) => !state.limitCut.chimeric,
  updateState: advanceDash,
  capture: captureDash,
  delayMs: Computed(dashDelay),
  task: {policy: ReplacePending, cancelOn: {triggerId: One("chimeric")}},
  postRun: warnDash,
})

let withOrb = (limitCut: limitCut, id, orb) => {
  let orbs = Dict.copy(limitCut.orbs)
  orbs->Dict.set(id, orb)
  {...limitCut, orbs}
}

let collectOrb = ({state, event, world}: context) =>
  switch (world.actor(event.id).id, Compass.measured(event.x), Compass.measured(event.y)) {
  | (Some(id), Some(x), Some(y)) =>
    switch Compass.bearingRadians({x: 100.0, y: 100.0}, {x, y}) {
    | Some(bearing) => {
        ...state,
        limitCut: withOrb(state.limitCut, id, {dir: direction8(bearing), order: Null.null}),
      }
    | None => state
    }
  | _ => state
  }

let canAssign = ({state, event}: context) =>
  !state.limitCut.chimeric && assignmentNumber(state, event.markerId)->Option.isSome

let warnAssignment = ({state, event, world}: context): decision<state> => {
  let cut = state.limitCut
  switch (assignmentNumber(state, event.markerId), world.actor(event.targetId).id) {
  | (Some(number), Some(id)) =>
    switch cut.orbs->Dict.get(id) {
    | Some(orb) if mod(number, 2) == 1 => {
        state: {...state, limitCut: withOrb(cut, id, {...orb, order: Null.make(number)})},
      }
    | _ =>
      switch firstAssignments->Map.get(number) {
      | Some(message) if !(cut.players->Array.includes(id)) =>
        let players = cut.players->Array.concat([id])
        let onYou = world.player.matches(id)
        let next = {...cut, players, number: onYou ? Null.make(number) : cut.number}
        let alerts = if onYou {
          [
            authoredAlert(
              message,
              ~options={severity: Info, durationMs: 30000.0, speechKey: "limitCutNumber"},
            )->withValues(dict{"number": Numeric(Int.toFloat(number))}),
          ]
        } else if players->Array.length == 4 && next.number->Null.toOption->Option.isNone {
          [authoredAlert("defamationLater", ~options=info)]
        } else {
          []
        }
        {state: {...state, limitCut: next}, alerts}
      | _ => {}
      }
    }
  | _ => {}
  }
}

let warnRotation = ({state}: context): decision<state> => {
  let orbs = state.limitCut.orbs->Dict.valuesToArray
  let at = number => orbs->Array.find(orb => orb.order->Null.toOption == Some(number))
  switch (at(1), at(3)) {
  | (Some(first), Some(second)) =>
    let clockwise = rotate8(first.dir, 2.0) == second.dir
    if clockwise || rotate8(first.dir, -2.0) == second.dir {
      {
        alerts: [
          authoredAlert(
            "orbRotation",
            ~options={
              ...info,
              values: dict{"dir": first.dir, "rotation": clockwise ? "cw" : "ccw"},
            },
          ),
        ],
      }
    } else {
      {diagnostic: InsufficientEvidence}
    }
  | _ => {diagnostic: InsufficientEvidence}
  }
}

let warnTower = ({state}: context): decision<state> => {
  let cut = state.limitCut
  // Every Firemeld is followed by this tower resolution, including when nobody soaks.
  let towerIndex = Math.Int.max(cut.towerIndex + 1, cut.dashIndex)
  let message = towerIndex > cut.dashIndex ? dashCall(cut.number, towerIndex) : None
  {
    state: {...state, limitCut: {...cut, towerIndex, dashIndex: towerIndex}},
    alerts: dashAlerts(message),
  }
}

let executionKey = event => ActionExecutions.actionExecutionKey(executionFields(event))
let shouldWarnFirst = ({state, event}: context) =>
  !state.limitCut.chimeric &&
  state.limitCut.dashIndex == 0 &&
  state.limitCut.scrambleAction->Null.toOption != Some(executionKey(event))

let warnFirstDash = ({state, event}: context): decision<state> => {
  state: {...state, limitCut: {...state.limitCut, scrambleAction: Null.make(executionKey(event))}},
  alerts: dashAlerts(dashCall(state.limitCut.number, 0)),
}

let startChimeric = ({state}: context) => {...state, limitCut: newLimitCut(true)}
let personal = ({event, world}: context) => world.player.matches(event.targetId)
let chimericNumber = (context: context) =>
  context.state.limitCut.chimeric &&
  personal(context) &&
  assignmentNumber(context.state, context.event.markerId)->Option.mapOr(false, number =>
    number <= 4
  )

let warnChimeric = ({state, event}: context): decision<state> =>
  switch assignmentNumber(state, event.markerId) {
  | Some(number) => {
      alerts: [
        authoredAlert("limitCutNumber", ~options={severity: Info, durationMs: 20000.0})->withValues(
          dict{"number": Numeric(Int.toFloat(number))},
        ),
      ],
    }
  | None => {}
  }
let defamationDelay = ({state, event}: context) =>
  1000.0 +. 3000.0 *. Int.toFloat(assignmentNumber(state, event.markerId)->Option.getOr(1))
let defamationMarker = (context: context) =>
  personal(context) && markerNumber(context.state, context.event.markerId) == Int.toFloat(0x014a)

let rules = [
  bindCombatantName({
    id: "limit-cut-orb",
    eventKind: AddedCombatant,
    match: {name: "Ball of Levin", level: One("5A")},
    updateState: collectOrb,
  }),
  bindMarkerObserver({
    id: "limit-cut-marker",
    eventKind: HeadMarker,
    condition: canAssign,
    postRun: warnAssignment,
  }),
  bindAbility({
    id: "limit-cut-rotation",
    eventKind: StartsUsing,
    match: {abilityId: One("817D"), source: boss},
    delayMs: Fixed(1500.0),
    task: {policy: ReplacePending, cancelOn: {triggerId: One("chimeric")}},
    postRun: warnRotation,
  }),
  bindExecution({
    id: "limit-cut-tower",
    eventKind: ActionExecution,
    match: {abilityId: Many(["8181", "8182"]), source: boss},
    condition: notChimeric,
    suppressMs: Fixed(1000.0),
    postRun: warnTower,
  }),
  bindAbility({
    id: "first-dash",
    eventKind: ActionEffect,
    match: {abilityId: One("817D"), source: boss},
    condition: shouldWarnFirst,
    postRun: warnFirstDash,
  }),
  bindAbility({
    id: "chimeric",
    eventKind: StartsUsing,
    match: {abilityId: One("81BB"), source: boss},
    updateState: startChimeric,
  }),
  bindMarkerObserver({
    id: "chimeric-number",
    eventKind: HeadMarker,
    condition: chimericNumber,
    postRun: warnChimeric,
  }),
  bindMarkerObserver({
    id: "chimeric-defamation",
    eventKind: HeadMarker,
    condition: chimericNumber,
    delayMs: Computed(defamationDelay),
    task: {policy: ReplacePending, cancelOn: {triggerId: One("chimeric")}},
    alert: authoredAlert("defamation", ~options={severity: Alarm}),
  }),
  bindMarkerObserver({
    id: "defamation-marker",
    eventKind: HeadMarker,
    condition: defamationMarker,
    alert: authoredAlert("defamation", ~options={severity: Alarm}),
  }),
]->Array.concat([nextDash])
