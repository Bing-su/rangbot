open EncounterDefinition

type markedComponent = {actors: array<string>, component: string}
type eggPose = {location: string, heading: string}
type egg = {actor: string, pose: Null.t<eggPose>, castEndsMs: float}
@tag("kind")
type mechanic =
  | @as("interception") Interception({expiresAtMs: float, order: dict<markedComponent>})
  | @as("salvo") Salvo({expiresAtMs: float, egg: Null.t<egg>})
type state = {mechanic: Null.t<mechanic>}

type coordinate = CompassGeometry.logCoordinate

type cast = {
  abilityId: string,
  sourceId: string,
  castTimeMs: float,
  x: option<coordinate>,
  y: option<coordinate>,
  heading: option<coordinate>,
}
type marker = {targetId: string, markerId: string}
type context<'event> = OrthosFloor.context<state, 'event>

let administrator = "Administrator"
let cast = castFrom(administrator)
let alpha = "Interceptor α"
let beta = "Interceptor β"
let gamma = "Interceptor γ"
let specter = castFrom("Orthos Specter")
let arenaCenter: CompassGeometry.point = {x: -300.0, y: -300.0}
let initialState = () => {mechanic: Null.null}
let ordinalMarkers = matchMarkers([("0186", "first"), ("0187", "second"), ("0188", "third")])
let componentCasts = matchAbility([("7ADB", "egg"), ("7ADC", "cube"), ("7ADD", "ball")])
let interceptionDurationMs = 12000.0
let salvoDurationMs = 8000.0

let extendOrder = (component, slot, actor, order, expiresAtMs, state) => {
  let existing = order->Dict.get(slot)
  let actorHasOtherSlot =
    order
    ->Dict.toArray
    ->Array.some(((otherSlot, mark)) => otherSlot != slot && mark.actors->Array.includes(actor))
  if actorHasOtherSlot || existing->Option.mapOr(false, mark => mark.component != component) {
    initialState()
  } else {
    // The two cube interceptors can both identify the same step.
    let actors = existing->Option.mapOr([], mark => mark.actors)
    if actors->Array.includes(actor) {
      state
    } else {
      let order = order->Dict.copy
      order->Dict.set(slot, {actors: actors->Array.concat([actor]), component})
      {mechanic: Null.make(Interception({expiresAtMs, order}))}
    }
  }
}

let collectComponent = (target, component) =>
  bindMarker({
    id: "interception-" ++ component,
    eventKind: HeadMarker,
    match: {markerId: Many(ordinalMarkers.keys), target},
    updateState: ({state, event, world, nowMs}: context<marker>) =>
      switch (
        state.mechanic->Null.toOption,
        ordinalMarkers.get(event.markerId),
        world.actor(event.targetId).id,
      ) {
      | (Some(Interception({expiresAtMs, order})), Some(slot), Some(actor)) =>
        nowMs >= expiresAtMs
          ? initialState()
          : extendOrder(component, slot, actor, order, expiresAtMs, state)
      | _ => state
      },
  })

let insufficient = (): decision<state> => {state: initialState(), diagnostic: InsufficientEvidence}

let announceInterception = ({event, state, nowMs}: context<cast>): decision<state> =>
  switch state.mechanic->Null.toOption {
  | Some(Interception({expiresAtMs, order})) =>
    switch (order->Dict.get("first"), order->Dict.get("second"), order->Dict.get("third")) {
    | (Some(first), Some(second), Some(third))
      if nowMs < expiresAtMs && Some(first.component) == componentCasts.get(event.abilityId) =>
      let values = dict{
        "first": first.component,
        "second": second.component,
        "third": third.component,
      }
      {
        state: initialState(),
        alerts: [
          authoredAlert(
            "interceptionSequence",
            ~options={severity: Info, durationMs: interceptionDurationMs, values},
          ),
        ],
      }
    | _ => insufficient()
    }
  | _ => {}
  }

let rotate = direction => CompassGeometry.rotateDirection(OrthosFloor.directions8, direction, _)
let cardinal = bearing => CompassGeometry.selectDirection(OrthosFloor.cardinals, bearing)

let adjacentCorner = (first, second) => {
  if rotate(first)(2.0) == second {
    Some(rotate(first)(1.0))
  } else if rotate(second)(2.0) == first {
    Some(rotate(second)(1.0))
  } else {
    None
  }
}

let salvoCallout = (first: eggPose, second: eggPose) => {
  let firstInward = rotate(first.location)(4.0) == first.heading
  let secondInward = rotate(second.location)(4.0) == second.heading
  let between = firstInward && secondInward
  let opposite = rotate(first.heading)(4.0) == second.heading
  if !between && (!opposite || firstInward == secondInward) {
    None
  } else {
    // In an opposed layout, the safe corner lies next to the inward-facing egg and across from the other.
    let (near, far) = firstInward ? (first, second) : (second, first)
    let farSide = between ? far.location : rotate(far.location)(4.0)
    adjacentCorner(near.location, farSide)->Option.map(safe => {
      let key = between ? "betweenEggs" : "safeCorner"
      authoredAlert(
        key,
        ~options={severity: Info, durationMs: salvoDurationMs, values: dict{"safe": safe}},
      )
    })
  }
}

let eggPose = (event: cast) =>
  switch (event.x, event.y, event.heading) {
  | (
      Some(CompassGeometry.Measured(x)),
      Some(CompassGeometry.Measured(y)),
      Some(CompassGeometry.Measured(heading)),
    ) =>
    CompassGeometry.bearingRadians(arenaCenter, {x, y})->Option.map(bearing => {
      location: cardinal(bearing),
      heading: cardinal(CompassGeometry.headingBearingRadians(heading)),
    })
  | _ => None
  }

let collectEgg = ({event, state, world, nowMs}: context<cast>): decision<state> =>
  switch state.mechanic->Null.toOption {
  | Some(Salvo({expiresAtMs})) if nowMs >= expiresAtMs => insufficient()
  | Some(Salvo({expiresAtMs, egg})) =>
    switch world.actor(event.sourceId).id {
    | None => {}
    | Some(actor) =>
      let previous = egg->Null.toOption
      let pose = eggPose(event)
      switch previous {
      | None =>
        let egg = Null.make({
          actor,
          pose: Null.fromOption(pose),
          castEndsMs: nowMs +. event.castTimeMs,
        })
        {state: {mechanic: Null.make(Salvo({expiresAtMs, egg}))}}
      | Some(egg) if egg.actor == actor => {}
      | Some(egg) =>
        // Distinct casts consume the pair. A callout requires overlapping windows and both poses.
        switch (egg.pose->Null.toOption, pose) {
        | (Some(first), Some(second)) if nowMs < egg.castEndsMs => {
            state: initialState(),
            alerts: salvoCallout(first, second)->Option.mapOr([], alert => [alert]),
          }
        | _ => insufficient()
        }
      }
    }
  | _ => {}
  }

let encounter = OrthosFloor.restarting(
  ~id="ew-deep-dungeon-eureka-orthos-81-90",
  ~zoneId="453",
  ~initialState,
  [
    onCast(
      "glass-punch",
      {abilityId: One("7FF7"), source: "Orthoiron Corse"},
      callout("global.awayFromFront"),
    ),
    onCast("moldy-sneeze", {abilityId: One("7FED"), source: "Orthos Gourmand"}, getBehind()),
    onCast(
      "demon-eye",
      {abilityId: One("7FF9"), source: "Orthos Catoblepas"},
      callout("global.lookAway"),
    ),
    onCast(
      "hex-eye",
      {abilityId: One("7FDB"), source: "Orthos Hecteyes"},
      callout("global.lookAway"),
    ),
    onCast(
      "hypnotize",
      {abilityId: One("7FE1"), source: "Orthos Deepeye"},
      callout("global.lookAway"),
    ),
    onCast("triple-trial", {abilityId: One("7FE4"), source: "Orthos Spartoi"}, getBehind()),
    specter("left-sweep", One("8008"), goRight()),
    specter("right-sweep", One("8009"), goLeft()),
    specter("ringing-burst", One("8007"), callout("global.getIn")),
    specter("surrounding-burst", One("8006"), callout("global.getOut")),
    onCast("scream", {abilityId: One("8004"), source: "Orthos Wraith"}, callout("global.getOut")),
    onCast(
      "blustering-blink",
      {abilityId: One("7FF4"), source: "Orthos Ahriman"},
      callout("global.awayFromFront"),
    ),
    onCast("nicker", {abilityId: One("8000"), source: "Orthos Pegasus"}, callout("global.getOut")),
    cast("peripheral-lasers", One("7AD7"), callout("global.getUnder")),
    cast("cross-lasers", One("7AD8"), callout("bossIntercardinal")),
    cast("laserstream", One("7AE0"), bigAoe()),
    bindAbility({
      id: "interceptor-cleanup",
      eventKind: StartsUsing,
      match: {abilityId: Many(["7AD7", "7AD8", "7AD9", "7ADE", "7AE0"]), source: administrator},
      updateState: _ => initialState(),
    }),
    bindAbility({
      id: "interception-start",
      eventKind: StartsUsing,
      match: {abilityId: One("7ADA"), source: administrator},
      updateState: ({event, nowMs}: context<cast>) => {
        let expiresAtMs = nowMs +. event.castTimeMs +. interceptionDurationMs
        {mechanic: Null.make(Interception({expiresAtMs, order: Dict.make()}))}
      },
    }),
    collectComponent(alpha, "egg"),
    collectComponent(beta, "cube"),
    collectComponent(gamma, "ball"),
    bindAbility({
      id: "interception-sequence",
      eventKind: StartsUsing,
      match: {abilityId: Many(componentCasts.keys)},
      postRun: announceInterception,
    }),
    bindAbility({
      id: "salvo-start",
      eventKind: StartsUsing,
      match: {abilityId: One("7ADF"), source: administrator},
      updateState: ({event, nowMs}: context<cast>) => {
        let expiresAtMs = nowMs +. event.castTimeMs +. salvoDurationMs
        {mechanic: Null.make(Salvo({expiresAtMs, egg: Null.null}))}
      },
    }),
    bindAbility({
      id: "salvo-eggs",
      eventKind: StartsUsing,
      match: {abilityId: One("8040"), source: alpha},
      postRun: collectEgg,
    }),
  ],
)
