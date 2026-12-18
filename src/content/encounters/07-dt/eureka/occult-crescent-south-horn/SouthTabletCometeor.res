open EncounterDefinition
module Fight = SouthHornState
module Position = SouthTabletPositions
module Input = CombatContext
module Rules = SouthHornRules
type state = Fight.state
type context = Fight.context

let tablet = Position.tablet
let evidenceDeadlineMs = Position.evidenceDeadlineMs
let sideOfMarker = (id): Fight.platform => id == "023E" ? N : S
let otherSide = (side: Fight.platform): Fight.platform => side == N ? S : N
let hasMeteor = (state: Fight.tablet) =>
  switch (state.meteorApplication->Null.toOption, state.cometeorAt->Null.toOption) {
  | (Some(application), Some(at)) => application >= at -. 250.0
  | _ => false
  }

type application = {application: Null.t<float>}
type resetContext = Fight.captured<application>
let resetMeteor = bindEffectPosition({
  id: "tablet-meteor-status-lost",
  eventKind: LosesEffect,
  match: {effectId: One("1102")},
  condition: ({event, world}: resetContext) => world.player.matches(event.targetId),
  capture: ({state}: resetContext) => {application: state.tablet.meteorApplication},
  delayMs: Fixed(6000.0),
  guard: ({state, capture}: resetContext) => state.tablet.meteorApplication == capture.application,
  postRun: ({state}: resetContext) => {
    state: {...state, tablet: {...state.tablet, meteorApplication: Null.null}},
  },
})

type launch = {
  complete: bool,
  markedSide: Null.t<Fight.platform>,
  waveAt: Null.t<float>,
  movement: Null.t<Fight.cometeor>,
}
type launchContext = Fight.captured<launch>
external captureMarker: positionRule<
  markerEvent,
  markerMatch,
  launchContext,
  state,
  Rules.result,
  launch,
> => trigger = "%identity"

let cometLaunch = captureMarker({
  id: "tablet-portentous-comet",
  eventKind: HeadMarker,
  match: {markerId: Many(["023E", "023F"])},
  condition: ({event, state}: launchContext) => {
    let {cometTargets, cometeorAt} = state.tablet
    let side = sideOfMarker(event.markerId)
    Option.isSome(cometeorAt->Null.toOption) &&
    !Dict.has(cometTargets, event.targetId) &&
    cometTargets->Dict.valuesToArray->Array.filter(candidate => candidate == side)->Array.length < 2
  },
  updateState: ({event, state}: launchContext) => {
    ...state,
    tablet: {
      ...state.tablet,
      cometTargets: Input.collect(
        state.tablet.cometTargets,
        event.targetId,
        sideOfMarker(event.markerId),
      ),
    },
  },
  capture: ({state, world}: launchContext) => {
    let {cometTargets, cometeorAt, cometeor} = state.tablet
    let targets = cometTargets->Dict.keysToArray
    let local =
      targets->Array.find(world.player.matches)->Option.flatMap(id => cometTargets->Dict.get(id))
    {
      complete: targets->Array.length == 4,
      markedSide: local->Null.fromOption,
      waveAt: cometeorAt,
      movement: cometeor,
    }
  },
  delayMs: Computed(
    ({capture}: launchContext) =>
      capture.complete && Option.isNone(capture.markedSide->Null.toOption) ? 9700.0 : 0.0,
  ),
  guard: ({capture, state}: launchContext) => capture.waveAt == state.tablet.cometeorAt,
  postRun: ({state, capture}: launchContext) =>
    switch (capture.complete, capture.movement->Null.toOption, capture.markedSide->Null.toOption) {
    | (true, Some(movement), Some(side)) =>
      let key =
        "cometLaunch." ++ Fight.platformKey(otherSide(side)) ++ "." ++ Fight.cometeorKey(movement)
      Some({alerts: [authoredAlert(key, ~options={durationMs: 16700.0})]})
    | (true, Some(_), None) =>
      let alert = hasMeteor(state.tablet)
        ? authoredAlert("launchOverBoss", ~options={durationMs: 7000.0})
        : authoredAlert("launchTowardsBoss", ~options={severity: Info, durationMs: 7000.0})
      Some({alerts: [alert]})
    | _ => None
    },
})
let tabletCometeor_updateState = ({event, nowMs, state}: context) => {
  let movement: Fight.cometeor = event.abilityId == "A2E4" ? Out : InKnockback
  {
    ...state,
    tablet: {
      ...state.tablet,
      cometeor: Null.make(movement),
      cometeorAt: Null.make(nowMs),
      cometTargets: dict{},
      meteorSide: Null.null,
    },
  }
}
let tabletCometeor_postRun = ({state, world, nowMs}: context): Rules.result => {
  let current = state.tablet
  switch (current.cometeor->Null.toOption, current.cometeorAt->Null.toOption) {
  | (Some(movement), Some(at))
    if at == nowMs -. evidenceDeadlineMs &&
      !(current.cometTargets->Dict.keysToArray->Array.some(world.player.matches)) =>
    let meteor = hasMeteor(current)
    let movement = Fight.cometeorKey(movement)
    let alert = switch Position.meteorSide(current, at) {
    | None if meteor =>
      authoredAlert("meteorMovement", ~options={values: dict{"movement": movement}})
    | None => authoredAlert("tabletMovement." ++ movement)
    | Some(side) =>
      let key = meteor ? "meteorSideMovement" : "tabletSideMovement"
      let direction = Fight.platformKey(meteor ? side : otherSide(side))
      authoredAlert(key, ~options={values: dict{"direction": direction, "movement": movement}})
    }
    Some({alerts: [alert]})
  | _ => None
  }
}
let tabletMeteorStatus_updateState = ({state, nowMs}: context) => {
  ...state,
  tablet: {...state.tablet, meteorApplication: Null.make(nowMs)},
}

let rules = [
  bindAbilityDecision({
    id: "tablet-cometeor",
    eventKind: StartsUsing,
    match: {source: tablet, abilityId: Many(["A2E4", "A2E5"])},
    updateState: tabletCometeor_updateState,
    delayMs: Fixed(evidenceDeadlineMs),
    postRun: tabletCometeor_postRun,
  }),
  bindEffect({
    id: "tablet-meteor-status",
    eventKind: GainsEffect,
    match: {effectId: One("1102")},
    condition: Fight.you,
    updateState: tabletMeteorStatus_updateState,
  }),
  resetMeteor,
  cometLaunch,
]
