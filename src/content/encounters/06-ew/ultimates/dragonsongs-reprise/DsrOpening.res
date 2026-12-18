open EncounterDefinition
open! DsrState
module Rules = DsrRules

type jumpCapture = {actor: actorReference, sampleFromMs: float}
let adelphelJump = Rules.positionToggle({
  id: "adelphel-knockback-direction",
  eventKind: NameToggle,
  match: {toggle: One("01")},
  condition: ({state, event, world}: captured<jumpCapture>) =>
    state.phase == Door &&
    !state.adelphelJumped &&
    world.actor(Some(event.id)).matchesReference(state.adelphel),
  updateState: ({state}: captured<jumpCapture>) => {...state, adelphelJumped: true},
  capture: ({state, nowMs}: captured<jumpCapture>) => {
    actor: state.adelphel,
    sampleFromMs: nowMs +. 100.0,
  },
  delayMs: Fixed(100.0),
  request: ({capture}: captured<jumpCapture>) =>
    requestPosition(capture.actor, capture.sampleFromMs),
  guard: ({state}: captured<jumpCapture>) => state.phase == Door,
  postRun: ({capture, world, query}: captured<jumpCapture>) => {
    let bearing =
      position(world, capture.actor, capture.sampleFromMs, query)->Option.flatMap(sample =>
        Compass.bearingRadians(center, {x: sample.x, y: sample.y})
      )
    let dir = bearing->Option.mapOr("unknown", bearing => rotate8(Input.direction4(bearing), 4.0))
    Rules.alerts([
      authoredAlert(
        "adelphel.adelphelLocation",
        ~options={...Rules.info, values: dict{"dir": dir}},
      ),
    ])
  },
})
let emptyDimension_postRun = ({state}: context): Rules.decision => {
  let key = state.phase == Door && !state.emptyDimension ? "dimensions.inAndTether" : "global.getIn"
  {state: {...state, emptyDimension: true}, alerts: [authoredAlert(key)]}
}
let faithUnmoving_condition = ({state}: context) => state.phase != ThordanReturn
let doorMarkers_condition = ({state} as context: context) => state.phase == Door && isYou(context)
let doorMarkers_postRun = context =>
  switch markerId(context) {
  | Some(marker) if marker == slashMarker => Rules.alert("slash.slashOnYou")
  | Some(marker) =>
    Rules.alerts(
      chainByMarker(marker)->Option.mapOr([], mark => [authoredAlert("shapes." ++ markKey(mark))]),
    )
  | _ => Rules.alerts([])
  }
let adelphelActor_updateState = ({state, event, world}: context) => {
  ...state,
  adelphel: world.actor(Some(event.sourceId)).reference,
}
let brightwingCounter_postRun = ({state}: context): Rules.decision => {
  let alerts = if state.brightwing <= 4 {
    [authoredAlert("brightwing.dive" ++ Int.toString(state.brightwing), ~options=Rules.info)]
  } else {
    []
  }
  {state: {...state, brightwing: state.brightwing + 1}, alerts}
}
let mercyConcealed_guard = ({state}: context) => state.phase == Thordan

let rules = [
  onCast("holiest-of-holy", {abilityId: One("62D4"), source: adelphel}, aoe()),
  onCast("holiest-hallowing", {abilityId: One("62D0"), source: adelphel}, interrupt()),
  bindAbility({
    id: "empty-dimension",
    eventKind: StartsUsing,
    match: {abilityId: One("62DA"), source: grinnaux},
    postRun: emptyDimension_postRun,
  }),
  onCast(
    "full-dimension",
    {abilityId: One("62DB"), source: grinnaux},
    castAlert(authoredAlert("global.getOut")),
  ),
  bindAbility({
    id: "faith-unmoving",
    eventKind: StartsUsing,
    match: {abilityId: One("62DC"), source: grinnaux},
    condition: faithUnmoving_condition,
    response: knockback(),
  }),
  bindMarkerObserver({
    id: "door-markers",
    eventKind: HeadMarker,
    condition: doorMarkers_condition,
    postRun: doorMarkers_postRun,
  }),
  bindAbility({
    id: "adelphel-actor",
    eventKind: ActionEffect,
    match: {abilityId: One("62D2"), source: adelphel},
    updateState: adelphelActor_updateState,
  }),
  adelphelJump,
  bindExecution({
    id: "brightwing-counter",
    eventKind: ActionExecution,
    match: {abilityId: One("6319")},
    suppressMs: Fixed(1000.0),
    postRun: brightwingCounter_postRun,
  }),
  bindAbility({
    id: "brightwing-move",
    eventKind: ActionEffect,
    match: {abilityId: One("6319"), source: "Ser Charibert"},
    condition: isYou,
    suppressMs: Fixed(1000.0),
    response: moveAway(~options={severity: Alert}, ()),
  }),
  bindEffect({
    id: "skyblind",
    eventKind: GainsEffect,
    match: {effectId: One("A65")},
    condition: isYou,
    delayMs: Computed(Rules.duration),
    response: moveAway(),
  }),
  bindAbility({
    id: "mercy-concealed",
    eventKind: StartsUsing,
    match: {abilityId: One("63C8"), source: thordan},
    guard: mercyConcealed_guard,
    delayMs: Computed(Rules.castTime),
    response: moveAway(),
  }),
]
