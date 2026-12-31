open EncounterDefinition
module Evidence = PositionEvidence
module Compass = CompassGeometry

type icon = | @as("out") Out | @as("in") In | @as("sides") Sides
type khadga = {startedAtMs: float, side: Null.t<string>}
type iconPhase = Opening(int) | Jump
type state = {
  image: Null.t<Evidence.reference>,
  icon: Null.t<icon>,
  iconPhase: iconPhase,
  khadga: Null.t<khadga>,
}
type markerCapture = {actor: Null.t<Evidence.reference>, startedAtMs: Null.t<float>}
type markerContext = {
  state: state,
  world: Evidence.world,
  event: targetEvent,
  capture: markerCapture,
  query: option<Evidence.outcome>,
}
type abilityEvent = {abilityId: string}
type abilityContext = {event: abilityEvent, state: state}
type imageEvent = {sourceId: string}
type imageContext = {event: imageEvent, world: Evidence.world, state: state}
type stateContext = {state: state}
type stateTime = {state: state, nowMs: float}
type position = {id: string, x: float, y: float}
type positionContext = {event: position, world: Evidence.world, state: state}

let rotate8 = CompassGeometry.rotate8
let direction8 = CompassGeometry.direction8
let direction4 = CompassGeometry.direction4

let source = "Asura"
let cast = castFrom(source)
let center: Compass.point = {x: 100.0, y: 100.0}
let iconForCast = matchAbility([("8C81", Out), ("8C83", In), ("8C85", Sides)])
let iconography: executionMatch = {abilityId: Many(iconForCast.keys), source}
let markerTiming: Evidence.timing = {maxAgeMs: 1000.0, timeoutMs: 800.0}

let iconKey = icon =>
  switch icon {
  | Out => "out"
  | In => "in"
  | Sides => "sides"
  }

let iconReminder = (icon, image) =>
  switch icon {
  | Sides =>
    let values =
      image == "N" || image == "S"
        ? dict{"first": "E", "second": "W"}
        : dict{"first": "N", "second": "S"}
    authoredAlert("iconSides", ~options={values, speechKey: "iconSidesSpeech"})
  | In | Out =>
    let direction = icon == In ? image : rotate8(image, 4.0)
    authoredAlert(
      "iconDirection",
      ~options={values: dict{"icon": iconKey(icon), "direction": direction}},
    )
  }

let positionWindow = (notBeforeMs): Evidence.options => {maxAgeMs: 4500.0, notBeforeMs}

let khadgaMarker = bindPositionMarker({
  id: "khadga-second-marker",
  eventKind: HeadMarker,
  match: {markerId: One("01C7")},
  condition: ({state}: markerContext) => state.khadga->Null.toOption->Option.isSome,
  capture: ({state, world, event}: markerContext) => {
    actor: world.actor(Some(event.targetId)).reference,
    startedAtMs: state.khadga->Null.map(khadga => khadga.startedAtMs),
  },
  guard: ({state, capture}: markerContext) =>
    state.khadga->Null.mapOr(false, khadga =>
      Some(khadga.startedAtMs) == capture.startedAtMs->Null.toOption
    ),
  request: ({world, capture}: markerContext) =>
    Evidence.missingPositionRequest(
      world,
      [capture.actor],
      positionWindow(capture.startedAtMs->Null.getOr(0.0)),
      markerTiming,
    ),
  postRun: ({state, world, capture, query}: markerContext) =>
    switch state.khadga->Null.toOption {
    | None => {}
    | Some(khadga) =>
      let direction =
        Evidence.sample(world, capture.actor, positionWindow(khadga.startedAtMs), query)
        ->Option.flatMap(point => Compass.bearingRadians(center, {x: point.x, y: point.y}))
        ->Option.map(direction8)
      switch direction {
      | Some(("E" | "W") as side) => {
          state: {...state, khadga: Null.make({...khadga, side: Null.make(side)})},
        }
      | _ => {diagnostic: InsufficientEvidence}
      }
    },
})

let markJump = ({state}: stateContext) => {...state, iconPhase: Jump}

let encounter = define({
  id: "ew-trial-asura",
  zoneId: Zone("470"),
  initialState: () => {
    image: Null.null,
    icon: Null.null,
    iconPhase: Opening(0),
    khadga: Null.null,
  },
  triggers: [
    cast("lower-realm", One("8CA1"), aoe()),
    cast("cutting-jewel", One("8CA0"), tankCleave()),
    onActionExecution(
      "ephemerality",
      {abilityId: One("8C96"), source},
      callout("avoidClones"),
      ~suppressMs=2000.0,
    ),
    bindAbility({
      id: "rotation-image",
      eventKind: StartsUsing,
      // Both observed and timed entries can establish the rotation before this cast.
      match: {...asCastMatch(iconography), phase: "fight/rotation"},
      updateState: markJump,
    }),
    bindAbility({
      id: "iconography",
      eventKind: StartsUsing,
      match: asCastMatch(iconography),
      postRun: ({event, state}: abilityContext) =>
        switch iconForCast.get(event.abilityId) {
        | None => {}
        | Some(icon) =>
          let prefix = state.iconPhase == Jump ? "jump." : "icon."
          let key = prefix ++ iconKey(icon)
          {
            state: {...state, icon: Null.make(icon)},
            alerts: [authoredAlert(key, ~options={speechKey: key ++ "Speech"})],
          }
        },
    }),
    bindExecution({
      id: "image",
      eventKind: ActionExecution,
      match: {abilityId: One("8C80"), source: "Asura Image"},
      updateState: ({event, world, state}: imageContext) => {
        ...state,
        image: world.actor(Some(event.sourceId)).reference,
      },
    }),
    bindExecution({
      id: "iconic-execution-release",
      eventKind: ActionExecution,
      match: {abilityId: One("8CB1"), source, phase: "fight/opening"},
      updateState: ({state}: stateContext) => {
        switch state.iconPhase {
        | Jump => state
        | Opening(2) => {...state, iconPhase: Jump}
        | Opening(count) => {...state, iconPhase: Opening(count + 1)}
        }
      },
    }),
    bindExecution({
      id: "iconic-execution-store",
      eventKind: ActionExecution,
      match: {abilityId: One("8CB2"), source},
      updateState: markJump,
    }),
    bindExecution({
      id: "iconic-execution-fixed",
      // The first three images appear north; later sets use a position observation.
      scope: Phase,
      eventKind: ActionExecution,
      match: {...iconography, phase: "fight/opening"},
      suppressMs: Fixed(1500.0),
      delayMs: Fixed(2000.0),
      postRun: ({event, state}: abilityContext) =>
        switch iconForCast.get(event.abilityId) {
        | Some(icon) if state.iconPhase != Jump => {
            state: {...state, icon: Null.null},
            alerts: [iconReminder(icon, "N")],
          }
        | _ => {}
        },
    }),
    bindSetPosition({
      id: "image-jump",
      eventKind: ActorSetPos,
      condition: ({event, world, state}: positionContext) =>
        state.image->Null.toOption->Option.isSome &&
        state.icon->Null.toOption->Option.isSome &&
        world.actor(Some(event.id)).matchesReference(state.image),
      postRun: ({state, event}: positionContext) =>
        switch (
          state.icon->Null.toOption,
          Compass.bearingRadians(center, {x: event.x, y: event.y}),
        ) {
        | (Some(icon), Some(bearing)) => {
            state: {...state, icon: Null.null, iconPhase: Jump},
            alerts: [iconReminder(icon, direction4(bearing))],
          }
        | _ => {diagnostic: InsufficientEvidence}
        },
    }),
    cast("face-of-wrath", Many(["8C90", "8C92"]), callout("blueHalf")),
    cast("face-of-delight", Many(["8C93", "8C95"]), callout("redHalf")),
    khadgaMarker,
    bindAbility({
      id: "khadga",
      eventKind: StartsUsing,
      match: {abilityId: One("8C88"), source},
      updateState: ({state, nowMs}: stateTime) => {
        ...state,
        khadga: Null.make({startedAtMs: nowMs, side: Null.null}),
      },
      delayMs: Fixed(4500.0),
      task: {policy: ReplacePending},
      postRun: ({state}: stateTime) => {
        let side = state.khadga->Null.toOption->Option.flatMap(khadga => khadga.side->Null.toOption)
        let next = {...state, khadga: Null.null}
        switch side {
        | None => {state: next, diagnostic: InsufficientEvidence}
        | Some(side) =>
          let values =
            side == "W"
              ? dict{"first": "SE", "second": "SW", "third": "E", "fourth": "W"}
              : dict{"first": "SW", "second": "SE", "third": "W", "fourth": "E"}
          {
            state: next,
            alerts: [
              authoredAlert(
                "khadga",
                ~options={durationMs: 19500.0, speechKey: "khadgaSpeech", values},
              ),
            ],
          }
        }
      },
    }),
  ],
})
