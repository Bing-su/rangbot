open EncounterDefinition
module Evidence = PositionEvidence
module Wolves = MoonlightWolves

type state = {
  moonlightOrderKnown: bool,
  received: int,
  cleaves: Wolves.cleaves,
  dash: int,
}
type stateContext = {state: state}
type cast = {abilityId: string, sourceId: string, castTimeMs: float}
type castContext = {event: cast, state: state, nowMs: float, world: Evidence.world}
type reignCapture = {actor: Null.t<Evidence.reference>, castEnd: float}
type moonlightCapture = {actor: Null.t<Evidence.reference>, slot: int}
type facingContext<'capture> = {
  event: cast,
  state: state,
  world: Evidence.world,
  nowMs: float,
  capture: 'capture,
  query: option<Evidence.outcome>,
}

let boss = "Howling Blade"
let bossCast = castFrom(boss)
let reign = Many(["A96D", "A96E", "A90F", "A910"])
let shadows = Many(["A97E", "A3DE", "A97F", "A3DF"])
let bites = Many(["A97C", "A376", "A97D", "A377"])
let cancelMoonlight: taskCancellation = {triggerId: One("moonlight-reset")}
let info = {severity: Info}

let initialState = () => {moonlightOrderKnown: false, received: 0, cleaves: Dict.make(), dash: 0}
let castDuration = ({event}: castContext) => event.castTimeMs

let matchesCapturedActor = (world: Evidence.world, actor, sourceId) =>
  world.actor(Some(sourceId)).matchesReference(actor)

let reignFacing = bindPositionCast({
  id: "reign-direction",
  eventKind: StartsUsing,
  match: {abilityId: reign, source: boss},
  delayMs: Computed(({event}: facingContext<reignCapture>) => event.castTimeMs +. 1200.0),
  capture: ({event, nowMs, world}: facingContext<reignCapture>) => {
    actor: world.actor(Some(event.sourceId)).reference,
    castEnd: nowMs +. event.castTimeMs,
  },
  guard: ({capture, event, world}: facingContext<reignCapture>) =>
    matchesCapturedActor(world, capture.actor, event.sourceId),
  request: ({world, capture}: facingContext<reignCapture>) =>
    Evidence.missingPositionRequest(
      world,
      [capture.actor],
      {maxAgeMs: 1200.0, notBeforeMs: capture.castEnd, required: "heading"},
      {maxAgeMs: 1000.0, timeoutMs: 1000.0},
    ),
  postRun: ({world, capture, query}: facingContext<reignCapture>) => {
    let inspected = Evidence.inspectReference(
      world,
      capture.actor,
      {maxAgeMs: 2200.0, notBeforeMs: capture.castEnd, required: "heading"},
      query,
    )
    switch inspected {
    | Evidence.Missing({reason}) => {diagnostic: missingPosition(reason)}
    | Evidence.Available({sample}) =>
      switch sample.heading {
      | None => {diagnostic: PositionHeadingMissing}
      | Some(heading) =>
        let bearing = CompassGeometry.headingBearingRadians(heading)
        let dir = CompassGeometry.rotate16(CompassGeometry.direction16(bearing), 8.0)
        {alerts: [authoredAlert("inDirection", ~options={...info, values: dict{"dir": dir}})]}
      }
    }
  },
})

let moonlightQuadrants = (
  {state, event, world, capture, query}: facingContext<moonlightCapture>,
): decision<state> => {
  let right = event.abilityId == "A97E" || event.abilityId == "A3DE"
  switch Wolves.moonlightCleave(world, event.sourceId, query, right) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(dir) =>
    let cleaves = Dict.copy(state.cleaves)
    cleaves->Dict.set(Int.toString(capture.slot), dir)
    let next = {...state, cleaves}
    let options = {...info, durationMs: 10000.0}
    switch (Wolves.moonlightQuadrant(cleaves, 1), Wolves.moonlightQuadrant(cleaves, 2)) {
    | (Some(first), Some(second)) => {
        state: next,
        alerts: [
          authoredAlert(
            "quadrants",
            ~options={...options, values: dict{"first": first, "second": second}},
          ),
        ],
      }
    | (Some(dir), _) if capture.slot <= 2 => {
        state: next,
        alerts: [authoredAlert("quadrant", ~options={...options, values: dict{"dir": dir}})],
      }
    | _ => {state: next}
    }
  }
}

let encounter = define({
  id: "dt-raid-r8n",
  zoneId: Zone("4EE"),
  initialState,
  resetOn: [actorControlReset(One("4000000F"))],
  triggers: [
    bossCast("pursuit", One("A38E"), aoe()),
    bindMarker({
      id: "great-divide",
      eventKind: HeadMarker,
      match: {markerId: One("0256")},
      response: sharedTankBuster(),
    }),
    bossCast("reign-later", reign, callout("inLater", ~options=info)),
    reignFacing,
    bindMarker({
      id: "heavensearth",
      eventKind: HeadMarker,
      match: {markerId: Many(["003E", "005D"])},
      response: stack(),
    }),
    bindAbility({
      id: "moonlight-reset",
      eventKind: StartsUsing,
      match: {abilityId: Many(["A97B", "A375"]), source: boss},
      updateState: _ => {
        moonlightOrderKnown: true,
        received: 0,
        cleaves: Dict.make(),
        dash: 0,
      },
    }),
    bindAbility({
      id: "moonlight-count",
      eventKind: ActionEffect,
      match: {abilityId: shadows, source: Wolves.moonlitShadow},
      updateState: ({state, world}: castContext) =>
        state.moonlightOrderKnown || Option.isSome(world.combatStart())
          ? {...state, moonlightOrderKnown: true, received: state.received + 1}
          : state,
    }),
    bindPositionCast({
      id: "moonlight-quadrants",
      eventKind: ActionEffect,
      match: {abilityId: shadows, source: Wolves.moonlitShadow},
      condition: ({state}: facingContext<moonlightCapture>) =>
        state.moonlightOrderKnown && state.received <= 4,
      delayMs: Fixed(100.0),
      task: {cancelOn: cancelMoonlight},
      capture: ({state, event, world}: facingContext<moonlightCapture>) => {
        slot: state.received,
        actor: world.actor(Some(event.sourceId)).reference,
      },
      guard: ({capture, event, world}: facingContext<moonlightCapture>) =>
        matchesCapturedActor(world, capture.actor, event.sourceId),
      request: ({event, world}: facingContext<moonlightCapture>) =>
        Wolves.moonlightPositionRequest(world, event.sourceId),
      postRun: moonlightQuadrants,
    }),
    bindAbility({
      id: "moonlight-dash-count",
      eventKind: StartsUsing,
      match: {abilityId: bites, source: Wolves.moonlitShadow},
      condition: ({state}: stateContext) => state.moonlightOrderKnown,
      updateState: ({state}: stateContext) => {...state, dash: state.dash + 1},
    }),
    bindAbility({
      id: "moonlight-move",
      eventKind: StartsUsing,
      match: {abilityId: bites, source: Wolves.moonlitShadow},
      condition: ({state}: castContext) => state.dash == 2,
      task: {cancelOn: cancelMoonlight},
      delayMs: Computed(castDuration),
      postRun: ({state}: castContext) =>
        switch Wolves.moonlightQuadrant(state.cleaves, 2) {
        | None => {diagnostic: InsufficientEvidence}
        | Some(dir) => {
            alerts: [authoredAlert("quadrant", ~options={...info, values: dict{"dir": dir}})],
          }
        },
    }),
    bindAbility({
      id: "shadowchase",
      eventKind: StartsUsing,
      match: {abilityId: Many(["A981", "A374"]), source: boss},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("behind"),
    }),
    bindAbility({
      id: "shadowchase-rotate",
      eventKind: StartsUsing,
      match: {abilityId: One("A374"), source: boss},
      suppressMs: Fixed(1000.0),
      delayMs: Computed(castDuration),
      alert: authoredAlert("rotate", ~options=info),
    }),
    bindMarker({
      id: "gust",
      eventKind: HeadMarker,
      match: {markerId: One("0178")},
      condition: isTarget,
      response: spread(),
    }),
    bossCast("ravenous-saber", One("A743"), bigAoe(~options={durationMs: 7000.0}, ())),
    bindAbility({
      id: "weal-lines",
      eventKind: StartsUsing,
      match: {abilityId: One("A989"), source: "Wolf of Stone"},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("lines"),
    }),
    bossCast(
      "tracking-tremors",
      One("A4E2"),
      callout("stackFive", ~options={...info, durationMs: 10000.0}),
    ),
    bindAbility({
      id: "weal-cardinals",
      eventKind: StartsUsing,
      match: {abilityId: One("A98D"), source: "Wolf of Stone"},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("cardinals"),
    }),
  ],
})
