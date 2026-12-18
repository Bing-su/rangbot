open EncounterDefinition

type route =
  | @as("unconfirmed") Unconfirmed
  | @as("pump") Pump
  | @as("no-pump") NoPump
  | @as("intake") Intake
  | @as("boulder") Boulder
  | @as("leak") Leak
  | @as("no-leak") NoLeak
type barrel = Blue | Boulders | Handled
type barrelPattern = {opening: array<barrel>, cycle: array<barrel>}
type state = {
  route: route,
  catapults: int,
  barrelsUntilMs: float,
  catapultCastPending: bool,
  lastCatapultEffect: Null.t<string>,
  seal: int,
}
type stateContext = {state: state}
type stateTime = {state: state, nowMs: float}
type sealEvent = {param1: string}
type sealContext = {state: state, event: sealEvent}
type ability = {abilityId: string}
type abilityContext = {state: state, event: ability}
type executionContext = {state: state, event: ActionExecutions.fields, nowMs: float}
type capturedBarrel = {seal: int, index: int}
type barrelContext = {state: state, capture: capturedBarrel, nowMs: float}

let patterns = route =>
  switch route {
  | Unconfirmed => {opening: [Blue, Blue], cycle: []}
  | Pump => {opening: [Blue, Blue, Handled, Handled], cycle: [Handled, Blue, Handled, Handled]}
  | NoPump | NoLeak => {opening: [Blue, Blue, Handled], cycle: [Handled, Handled]}
  | Intake => {opening: [Blue, Blue, Handled, Handled], cycle: [Blue, Handled, Handled, Handled]}
  | Boulder => {opening: [Blue, Blue, Boulders, Handled], cycle: [Handled, Blue, Boulders, Handled]}
  | Leak => {opening: [Blue, Blue, Handled], cycle: [Blue, Handled, Handled]}
  }

let initialState = (): state => {
  route: Unconfirmed,
  catapults: 0,
  barrelsUntilMs: 0.0,
  catapultCastPending: false,
  lastCatapultEffect: Null.null,
  seal: 0,
}
let info = {severity: Info}
let geryon = "Geryon the Steer"
let cast = castFrom(geryon)

let barrelWarning = (route, index) => {
  let {opening, cycle} = patterns(route)
  let openingLength = opening->Array.length
  let cycleLength = cycle->Array.length
  let mechanism = if index < openingLength {
    opening->Array.get(index)
  } else if cycleLength != 0 {
    cycle->Array.get(mod(index - openingLength, cycleLength))
  } else {
    None
  }
  switch mechanism {
  | Some(Blue) => [authoredAlert("standOnBlue", ~options=info)]
  | Some(Boulders) => [authoredAlert("avoidBoulders", ~options=info)]
  | _ => []
  }
}

let markRoute = (route, {state}: stateContext) => {...state, route}

let triggers = [
  bindSystemLog({
    id: "geryon-seal",
    eventKind: SystemLogMessage,
    match: {id: One("7DC"), param1: Many(["1068", "1070", "106D"])},
    updateState: ({state, event}: sealContext) => {
      let route = switch event.param1 {
      | "1068" => Pump
      | "106D" => NoLeak
      | _ => Unconfirmed
      }
      {...initialState(), route, seal: state.seal + 1}
    },
  }),
  bindAbility({
    id: "geryon-no-pump",
    eventKind: StartsUsing,
    match: {abilityId: One("74D6"), source: geryon},
    updateState: markRoute(NoPump, _),
  }),
  bindMapEffect({
    id: "geryon-intake",
    eventKind: MapEffect,
    match: {flags: One("00020001"), location: One("09")},
    updateState: markRoute(Intake, _),
  }),
  bindMapEffect({
    id: "geryon-boulder",
    eventKind: MapEffect,
    match: {flags: One("20000004"), location: One("0A")},
    updateState: markRoute(Boulder, _),
  }),
  bindAbility({
    id: "geryon-leak",
    eventKind: ActionEffect,
    match: {abilityId: One("74D8"), source: geryon},
    updateState: markRoute(Leak, _),
  }),
  bindAbility({
    id: "geryon-route-effect-fallback",
    eventKind: ActionEffect,
    match: {abilityId: Many(["74D9", "74DA"]), source: geryon},
    condition: ({state}: abilityContext) => state.route == Unconfirmed,
    updateState: ({state, event}: abilityContext) => {
      ...state,
      route: event.abilityId == "74D9" ? Intake : Boulder,
    },
  }),
  cast("colossal-strike", One("74CF"), tankBuster({})),
  cast("subterranean-shudder", One("74D2"), aoe()),
  cast("exploding-catapult", One("74C7"), aoe()),
  bindPositionCast({
    id: "catapult-barrels",
    eventKind: StartsUsing,
    match: {abilityId: One("74C7"), source: geryon},
    updateState: ({state, nowMs}: barrelContext) => {
      ...state,
      catapults: state.catapults + 1,
      barrelsUntilMs: nowMs +. 17000.0,
      catapultCastPending: true,
    },
    capture: ({state}: barrelContext) => {seal: state.seal, index: state.catapults - 1},
    guard: ({capture, state}: barrelContext) => capture.seal == state.seal,
    delayMs: Fixed(6500.0),
    postRun: ({capture, state}: barrelContext) => {
      alerts: barrelWarning(state.route, capture.index),
    },
  }),
  bindAbility({
    id: "catapult-effect",
    eventKind: ActionEffect,
    match: {abilityId: One("74C7"), source: geryon},
    updateState: ({state, event, nowMs}: executionContext) => {
      let action = ActionExecutions.actionExecutionKey(event)
      if state.lastCatapultEffect->Null.toOption == Some(action) {
        state
      } else {
        // If the cast's barrel window is still open, that cast already counted this action.
        let counted = state.catapultCastPending && nowMs <= state.barrelsUntilMs
        {
          ...state,
          catapults: state.catapults + (counted ? 0 : 1),
          catapultCastPending: false,
          lastCatapultEffect: Null.make(action),
        }
      }
    },
  }),
  cast("shockwave", One("74CE"), knockback()),
  bindAbility({
    id: "runaway-runoff",
    eventKind: StartsUsing,
    match: {abilityId: One("74D7"), source: geryon},
    delayMs: Fixed(3000.0),
    alert: authoredAlert("knockbackOntoBlue"),
  }),
  bindAbility({
    id: "colossal-swing",
    eventKind: StartsUsing,
    match: {abilityId: One("74D1"), source: geryon},
    postRun: ({nowMs, state}: stateTime) => {
      let message = nowMs < state.barrelsUntilMs ? "behindOnBlue" : "global.getBehind"
      {alerts: [authoredAlert(message)]}
    },
  }),
  cast("colossal-launch", One("74C8"), callout("standOnRed")),
  cast("colossal-charge-left", One("74CD"), callout("rightBlue", ~options=info)),
  cast("colossal-charge-right", One("74CC"), callout("leftBlue", ~options=info)),
  cast("gigantomill-left", One("74CA"), goLeft(~options=info, ())),
  cast("gigantomill-right", One("74C9"), goRight(~options=info, ())),
]
