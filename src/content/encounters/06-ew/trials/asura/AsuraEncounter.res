open EncounterDefinition
module Evidence = PositionEvidence
module Compass = CompassGeometry

type icon = | @as("out") Out | @as("in") In | @as("sides") Sides
type khadga = {startedAtMs: float, side: Null.t<string>}
type state = {
  image: Null.t<Evidence.reference>,
  icon: Null.t<icon>,
  openingReleases: array<string>,
  sawJump: bool,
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
type releaseEvent = {actionSequence: string}
type releaseContext = {event: releaseEvent, state: state}
type stateContext = {state: state}
type stateTime = {state: state, nowMs: float}
type position = {id: string, x: float, y: float}
type positionContext = {event: position, world: Evidence.world, state: state}
type actorSetPos = ActorSetPos
type positionRule = {
  id: string,
  eventKind: actorSetPos,
  condition: positionContext => bool,
  postRun: positionContext => decision<state>,
}
external bindPositionMarker: EncounterDefinition.positionRule<
  markerEvent,
  markerMatch,
  'context,
  'state,
  decision<'state>,
  'capture,
> => trigger = "%identity"
external bindPosition: positionRule => trigger = "%identity"

let rotate8 = CompassGeometry.rotate8
let direction8 = CompassGeometry.direction8
let direction4 = CompassGeometry.direction4

let source = "Asura"
let cast = castFrom(source)
let center: Compass.point = {x: 100.0, y: 100.0}
let iconForCast = matchAbility([("8C81", Out), ("8C83", In), ("8C85", Sides)])
let iconography: castMatch = {abilityId: Many(iconForCast.keys), source}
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

let markJump = ({state}: stateContext) => {...state, sawJump: true}

let encounter = define({
  id: "ew-trial-asura",
  zoneId: Zone("470"),
  initialState: () => {
    image: Null.null,
    icon: Null.null,
    openingReleases: [],
    sawJump: false,
    khadga: Null.null,
  },
  triggers: [
    cast("lower-realm", One("8CA1"), aoe()),
    cast("cutting-jewel", One("8CA0"), tankCleave()),
    onActionEffect(
      "ephemerality",
      {abilityId: One("8C96"), source},
      callout("avoidClones"),
      ~suppressMs=2000.0,
    ),
    bindAbility({
      id: "rotation-image",
      eventKind: StartsUsing,
      // Both observed and timed entries can establish the rotation before this cast.
      match: {...iconography, phase: "fight/rotation"},
      updateState: markJump,
    }),
    bindAbility({
      id: "iconography",
      eventKind: StartsUsing,
      match: iconography,
      postRun: ({event, state}: abilityContext) =>
        switch iconForCast.get(event.abilityId) {
        | None => {}
        | Some(icon) =>
          let prefix = state.sawJump ? "jump." : "icon."
          let key = prefix ++ iconKey(icon)
          {
            state: {...state, icon: Null.make(icon)},
            alerts: [authoredAlert(key, ~options={speechKey: key ++ "Speech"})],
          }
        },
    }),
    bindAbility({
      id: "image",
      eventKind: ActionEffect,
      match: {abilityId: One("8C80"), source: "Asura Image"},
      updateState: ({event, world, state}: imageContext) => {
        ...state,
        image: world.actor(Some(event.sourceId)).reference,
      },
    }),
    bindAbility({
      id: "iconic-execution-release",
      eventKind: ActionEffect,
      match: {abilityId: One("8CB1"), source, phase: "fight/opening"},
      updateState: ({event, state}: releaseContext) => {
        // The third release ends the opening's fixed placements.
        if state.sawJump || state.openingReleases->Array.includes(event.actionSequence) {
          state
        } else {
          let openingReleases = state.openingReleases->Array.concat([event.actionSequence])
          {...state, openingReleases, sawJump: openingReleases->Array.length == 3}
        }
      },
    }),
    bindAbility({
      id: "iconic-execution-store",
      eventKind: ActionEffect,
      match: {abilityId: One("8CB2"), source},
      updateState: markJump,
    }),
    bindAbility({
      id: "iconic-execution-fixed",
      // The first three images appear north; later sets use a position observation.
      scope: Phase,
      eventKind: ActionEffect,
      match: {...iconography, phase: "fight/opening"},
      suppressMs: Fixed(1500.0),
      delayMs: Fixed(2000.0),
      postRun: ({event, state}: abilityContext) =>
        switch iconForCast.get(event.abilityId) {
        | Some(icon) if !state.sawJump => {
            state: {...state, icon: Null.null},
            alerts: [iconReminder(icon, "N")],
          }
        | _ => {}
        },
    }),
    bindPosition({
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
            state: {...state, icon: Null.null, sawJump: true},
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
