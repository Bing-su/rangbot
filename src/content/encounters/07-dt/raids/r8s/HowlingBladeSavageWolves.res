open EncounterDefinition
module Fight = HowlingBladeSavageState
module Wolves = MoonlightWolves
module Evidence = PositionEvidence
type state = Fight.state
type context = Fight.context
type shadowCapture = {slot: Null.t<int>, actor: Null.t<Evidence.reference>}
type shadow = Fight.captured<shadowCapture>

let boss = Fight.boss
let info = {severity: Info}
let phases = matchAbility([
  ("A3C8", "adds"),
  ("A3CB", "rage"),
  ("A3C1", "moonlight"),
  ("A471", "twofold"),
  ("A477", "champion"),
  ("A478", "champion"),
])
let phaseIds = phases.keys
let elements = ["1127", "1128"]
let markers = ["005D", "008B"]
let shadows = ["A3E0", "A3E1"]
let dashes = ["A3C2", "A3C3"]
let cancelPhaseWork: taskCancellation = {triggerId: Many(["phase", "phase-two"])}
let moonlitShadow = Wolves.moonlitShadow

let nextMoonlightCount = (count, observedPull) =>
  switch count->Null.toOption {
  | Some(previous) => Null.make(previous + 1)
  | None => observedPull ? Null.make(1) : Null.null
  }

let group = duration =>
  if duration < 22000.0 {
    1
  } else if duration < 38000.0 {
    2
  } else {
    3
  }

let changePhase = ({state, event}: context) => {
  let moonlight = event.abilityId == "A3C1" ? Null.make(0) : Null.null
  {
    ...state,
    phase: phases.get(event.abilityId)->Option.getOr(state.phase),
    group: 0,
    element: Null.null,
    predation: 0,
    surges: 0,
    firstTarget: Null.null,
    markerWave: 0,
    spread: false,
    stack: Null.null,
    shadowCount: moonlight,
    cleaves: Dict.make(),
    dash: moonlight,
    barrage: [],
    circuitStart: Null.null,
    circuitPlatform: Null.null,
    circuitWave: 0,
  }
}

let ownTether = ({event, world}: context) => world.player.matches(event.sourceId)
let warnTether = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.id == "014F" ? "greenSide" : "yellowSide", ~options=info)],
}

let inAdds = ({state}: context) => state.phase == "adds"
let personalAdds = context => inAdds(context) && Fight.personal(context)
let elementAlert = (element, number, severity) =>
  authoredAlert("packElement", ~options={severity: severity})->withValues(
    dict{"element": Text(element), "number": Numeric(Int.toFloat(number))},
  )

let warnElement = ({event, state}: context): decision<state> => {
  let element = event.effectId == "1127" ? "Stone" : "Wind"
  let number = group(event.durationMs)
  {
    state: {...state, element: Null.make(element), group: number},
    alerts: [elementAlert(element, number, Info)],
  }
}
let cleanElement = ({state}: context) => {...state, group: 0, element: Null.null}

let warnPredation = ({state, event}: context): decision<state> =>
  switch state.firstTarget->Null.toOption {
  | None => {state: {...state, firstTarget: Null.make(event.target)}}
  | Some(first) => {
      state: {...state, firstTarget: Null.null, predation: state.predation + 1},
      alerts: [
        authoredAlert(
          "predation",
          ~options={...info, values: dict{"first": first, "second": event.target}},
        ),
      ],
    }
  }

let firstPop = (context: context) => inAdds(context) && context.event.durationMs < 2000.0
let secondPop = (context: context) => inAdds(context) && context.event.durationMs > 2000.0
let countSurge = ({state}: context) => {...state, surges: state.surges + 1}
let warnPop = (severity, ready) =>
  ({state}: context): decision<state> =>
    switch state.element->Null.toOption {
    | Some(element) if state.group == state.predation && ready(state) => {
        alerts: [elementAlert(element, state.group, severity)],
      }
    | _ => {}
    }

let stackingPhase = ({state}: context) => state.phase == "rage" || state.phase == "moonlight"
let rememberStack = (context: context) => {
  let {event, state} = context
  if event.markerId == "005D" {
    let target: Fight.named = {id: event.targetId, name: event.target}
    {...state, stack: Null.make(target)}
  } else {
    {...state, spread: state.spread || Fight.personal(context)}
  }
}

let warnStackSpread = ({state, world}: context): decision<state> => {
  let first = state.markerWave == 0
  let behind = !first && state.phase == "rage"
  let next = {...state, markerWave: state.markerWave + 1, spread: false, stack: Null.null}
  if state.spread {
    let key = first ? "spreadStack" : behind ? "spreadBehind" : "global.spread"
    {state: next, alerts: [authoredAlert(key, ~options=info)]}
  } else {
    switch state.stack->Null.toOption {
    | None => {state: next}
    | Some(target) =>
      let you = world.player.matches(target.id)
      let key = if first {
        you ? "selfSpread" : "stackSpread"
      } else if behind {
        you ? "selfBehind" : "stackBehind"
      } else if you {
        "global.stackOnYou"
      } else {
        "global.stackOnPlayer"
      }
      let options = you ? info : {...info, values: dict{"player": target.name}}
      {state: next, alerts: [authoredAlert(key, ~options)]}
    }
  }
}

let countShadow = ({state, world}: context) => {
  ...state,
  shadowCount: nextMoonlightCount(state.shadowCount, world.combatStart()->Option.isSome),
}
let shadowReady = ({state}: shadow) =>
  state.shadowCount->Null.toOption->Option.mapOr(false, count => count <= 4)
let captureShadow = ({state, world, event}: shadow): shadowCapture => {
  slot: state.shadowCount,
  actor: world.actor(Some(event.sourceId)).reference,
}
let sameShadow = ({capture, world, event}: shadow) =>
  world.actor(Some(event.sourceId)).matchesReference(capture.actor)
let requestShadow = ({event, world}: shadow) =>
  Wolves.moonlightPositionRequest(Fight.evidenceWorld(world), event.sourceId)

let warnQuadrants = (context: shadow): decision<state> => {
  let {event, state, capture, world} = context
  let observed = Wolves.moonlightCleave(
    Fight.evidenceWorld(world),
    event.sourceId,
    context.query,
    event.abilityId == "A3E0",
  )
  switch (capture.slot->Null.toOption, observed) {
  | (Some(slot), Some(dir)) =>
    let cleaves = Dict.copy(state.cleaves)
    cleaves->Dict.set(Int.toString(slot), dir)
    let next = {...state, cleaves}
    switch (Wolves.moonlightQuadrant(cleaves, 1), Wolves.moonlightQuadrant(cleaves, 2)) {
    | (Some(first), Some(second)) => {
        state: next,
        alerts: [
          authoredAlert(
            "quadrants",
            ~options={...info, durationMs: 10000.0, values: dict{"first": first, "second": second}},
          ),
        ],
      }
    | (Some(dir), None) if slot <= 2 => {
        state: next,
        alerts: [
          authoredAlert(
            "direction",
            ~options={...info, durationMs: 10000.0, values: dict{"dir": dir}},
          ),
        ],
      }
    | _ => {state: next}
    }
  | _ => {diagnostic: InsufficientEvidence}
  }
}

let countDash = ({state, world}: context) => {
  ...state,
  dash: nextMoonlightCount(state.dash, world.combatStart()->Option.isSome),
}
let dashIs = count => ({state}: context) => state.dash->Null.toOption == Some(count)
let afterCast = ({event}: context) => event.castTimeMs +. 1000.0

let warnSecond = ({state}: context): decision<state> =>
  switch Wolves.moonlightQuadrant(state.cleaves, 2) {
  | Some(dir) => {
      alerts: [authoredAlert("direction", ~options={...info, values: dict{"dir": dir}})],
    }
  | None => {diagnostic: InsufficientEvidence}
  }

let rules = [
  bindAbility({
    id: "phase",
    eventKind: StartsUsing,
    match: {abilityId: Many(phaseIds), source: "Howling Blade"},
    suppressMs: Fixed(1000.0),
    updateState: changePhase,
  }),
  bindTether({
    id: "pack-tether",
    eventKind: Tether,
    match: {id: Many(["014F", "0150"])},
    condition: ownTether,
    postRun: warnTether,
  }),
  bindEffect({
    id: "pack-debuff",
    eventKind: GainsEffect,
    match: {effectId: Many(elements)},
    condition: personalAdds,
    postRun: warnElement,
  }),
  bindEffect({
    id: "pack-cleanup",
    eventKind: LosesEffect,
    match: {effectId: Many(elements)},
    condition: Fight.personal,
    updateState: cleanElement,
  }),
  bindMarker({
    id: "pack-predation",
    eventKind: HeadMarker,
    match: {markerId: One("0017")},
    condition: inAdds,
    postRun: warnPredation,
  }),
  bindEffect({
    id: "pack-first-pop",
    eventKind: GainsEffect,
    match: {effectId: One("B7D")},
    condition: firstPop,
    delayMs: Computed(Fight.receiveDuration),
    task: {cancelOn: cancelPhaseWork},
    guard: inAdds,
    suppressMs: Fixed(1000.0),
    postRun: warnPop(Info, _ => true),
  }),
  bindEffect({
    id: "pack-surge-count",
    eventKind: GainsEffect,
    match: {effectId: One("B7D")},
    condition: secondPop,
    suppressMs: Fixed(1000.0),
    updateState: countSurge,
  }),
  bindEffect({
    id: "pack-second-pop",
    eventKind: GainsEffect,
    match: {effectId: One("B7D")},
    condition: secondPop,
    delayMs: Computed(Fight.receiveDuration),
    task: {cancelOn: cancelPhaseWork},
    guard: inAdds,
    suppressMs: Fixed(1000.0),
    postRun: warnPop(Alarm, state => [1, 3, 5]->Array.includes(state.surges)),
  }),
  bindMarker({
    id: "stack-spread-collect",
    eventKind: HeadMarker,
    match: {markerId: Many(markers)},
    condition: stackingPhase,
    updateState: rememberStack,
  }),
  bindMarker({
    id: "stack-spread",
    eventKind: HeadMarker,
    match: {markerId: Many(markers)},
    condition: stackingPhase,
    task: {cancelOn: {triggerId: Many(["phase", "phase-two", "circuit-end"])}},
    delayMs: Fixed(100.0),
    suppressMs: Fixed(1000.0),
    postRun: warnStackSpread,
  }),
  bindAbility({
    id: "moonlight-count",
    eventKind: ActionEffect,
    match: {abilityId: Many(shadows), source: moonlitShadow},
    updateState: countShadow,
  }),
  bindPositionCast({
    id: "moonlight-quadrants",
    eventKind: ActionEffect,
    match: {abilityId: Many(shadows), source: moonlitShadow},
    condition: shadowReady,
    delayMs: Fixed(100.0),
    task: {cancelOn: cancelPhaseWork},
    capture: captureShadow,
    guard: sameShadow,
    request: requestShadow,
    postRun: warnQuadrants,
  }),
  bindAbility({
    id: "moonlight-dash",
    eventKind: StartsUsing,
    match: {abilityId: Many(dashes), source: moonlitShadow},
    updateState: countDash,
  }),
  bindAbility({
    id: "moonlight-second",
    eventKind: StartsUsing,
    match: {abilityId: Many(dashes), source: moonlitShadow},
    condition: dashIs(2),
    task: {cancelOn: cancelPhaseWork},
    delayMs: Computed(Fight.castDuration),
    postRun: warnSecond,
  }),
  bindAbility({
    id: "moonlight-cardinals",
    eventKind: StartsUsing,
    match: {abilityId: Many(dashes), source: moonlitShadow},
    condition: dashIs(4),
    task: {cancelOn: cancelPhaseWork},
    delayMs: Computed(afterCast),
    alert: authoredAlert("cardinals"),
  }),
]
