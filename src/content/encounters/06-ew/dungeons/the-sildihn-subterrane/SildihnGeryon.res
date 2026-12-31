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
  seal: int,
}
type stateContext = {state: state}
type stateTime = {state: state, nowMs: float}
type sealEvent = {param1: string}
type sealContext = {state: state, event: sealEvent}
type ability = {abilityId: string}
type abilityContext = {state: state, event: ability}
type capturedBarrel = {seal: int, index: int}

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
  seal: 0,
}
let boss = enemy("Geryon the Steer")
let catapult = "74C7"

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

let recordLaunch = ({state, nowMs}: Observation.receipt<state>) => {
  ...state,
  catapults: state.catapults + 1,
  barrelsUntilMs: nowMs +. 17000.0,
  catapultCastPending: true,
}

let launch = Observation.State((state: state) => {seal: state.seal, index: state.catapults - 1})
let route = Observation.State((state: state) => state.route)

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
    match: {abilityId: One("74D6"), source: boss.name},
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
  bindExecution({
    id: "geryon-leak",
    eventKind: ActionExecution,
    match: {abilityId: One("74D8"), source: boss.name},
    updateState: markRoute(Leak, _),
  }),
  bindExecution({
    id: "geryon-route-effect-fallback",
    eventKind: ActionExecution,
    match: {abilityId: Many(["74D9", "74DA"]), source: boss.name},
    condition: ({state}: abilityContext) => state.route == Unconfirmed,
    updateState: ({state, event}: abilityContext) => {
      ...state,
      route: event.abilityId == "74D9" ? Intake : Boulder,
    },
  }),
  boss.cast("colossal-strike", ["74CF"], tankBuster()),
  boss.cast("subterranean-shudder", ["74D2"], aoe()),
  boss.cast("exploding-catapult", [catapult], aoe()),
  boss.casts([(catapult, ())])->Observation.at(
    AfterStart(6500.0),
    "catapult-barrels",
    ~updateState=recordLaunch,
    ~capture=launch,
    ~guard=(launch, state) => launch.seal == state.seal,
    ~read=route,
    (_, launch, route) => {alerts: barrelWarning(route, launch.index)},
  ),
  bindExecution({
    id: "catapult-effect",
    eventKind: ActionExecution,
    match: {abilityId: One(catapult), source: boss.name},
    updateState: ({state, nowMs}: stateTime) => {
      // If the cast's barrel window is still open, that cast already counted this action.
      let counted = state.catapultCastPending && nowMs <= state.barrelsUntilMs
      {
        ...state,
        catapults: state.catapults + (counted ? 0 : 1),
        catapultCastPending: false,
      }
    },
  }),
  boss.cast("shockwave", ["74CE"], knockback()),
  boss.cast("runaway-runoff", ["74D7"], callout("knockbackOntoBlue"), ~at=AfterStart(3000.0)),
  boss.decideCast("colossal-swing", ["74D1"], ({nowMs, state}: stateTime) =>
    announce(nowMs < state.barrelsUntilMs ? "behindOnBlue" : "global.getBehind")
  ),
  boss.cast("colossal-launch", ["74C8"], callout("standOnRed")),
  boss.cast("colossal-charge-left", ["74CD"], callout("rightBlue", ~options=info)),
  boss.cast("colossal-charge-right", ["74CC"], callout("leftBlue", ~options=info)),
  boss.cast("gigantomill-left", ["74CA"], goLeft(~options=info, ())),
  boss.cast("gigantomill-right", ["74C9"], goRight(~options=info, ())),
]
