open EncounterDefinition
module Data = EndsingerExtremeState
module Evidence = PositionEvidence
module Compass = CompassGeometry

type state = Data.state
type capture = {actor: Null.t<Evidence.reference>, expiresAt: float}
type event = {
  abilityId: string,
  targetId: string,
  sourceId: string,
  count: string,
  x?: Compass.logCoordinate,
  y?: Compass.logCoordinate,
  heading?: Compass.logCoordinate,
}
type headContext = {
  state: state,
  event: event,
  world: Evidence.world,
  nowMs: float,
  capture: capture,
  query: option<Evidence.outcome>,
}

external bindPositionTether: positionRule<
  tetherEvent,
  tetherMatch,
  headContext,
  state,
  decision<state>,
  capture,
> => trigger = "%identity"

let sixHeadSlots = ["E", "NE", "NW", "W", "SE", "SW"]
let rewindStep = Map.fromArray([("178", 2), ("179", 1), ("17A", 0)])
let info = {severity: Info}

let oppositeCardinal = heading =>
  Compass.direction4(Compass.headingBearingRadians(heading) +. Compass.pi)

let headSide = ({x, y}: Compass.point, direction) =>
  switch direction {
  | "N" => y < Data.center
  | "E" => x > Data.center
  | "S" => y > Data.center
  | "W" => x < Data.center
  | _ => false
  }

let resolveFive = (heads: dict<Data.head>, index) => {
  let all = heads->Dict.valuesToArray
  if all->Array.length != 5 || all->Array.some(head => head.mechanics->Array.length <= index) {
    None
  } else {
    let direction =
      all
      ->Array.find(head => {
        let first = head.mechanics->Array.get(0)
        first != Some("aoe") && first != Some("donut")
      })
      ->Option.flatMap(head => head.mechanics->Array.get(index))
    switch direction {
    | None | Some("aoe" | "donut") => None
    | Some(direction) =>
      let safe =
        all->Array.filter(head =>
          head.mechanics->Array.get(index) == Some("donut") && headSide(head.position, direction)
        )
      safe->Array.length == 1
        ? safe->Array.get(0)->Option.map(head => Data.quadrant(head.position))
        : None
    }
  }
}

let activePhase = ({state, nowMs}: headContext, count) =>
  state.headPhase
  ->Null.toOption
  ->Option.mapOr(false, phase => phase.count == count && nowMs < phase.endsAt)

let ownsPhase = (context: headContext, count) =>
  activePhase(context, count) &&
  context.state.headPhase
  ->Null.toOption
  ->Option.mapOr(false, phase => phase.endsAt == context.capture.expiresAt)

let captureHead = ({state, world}: headContext, id): capture => {
  actor: world.actor(Some(id)).reference,
  expiresAt: state.headPhase->Null.toOption->Option.mapOr(0.0, phase => phase.endsAt),
}

let request = ({world, capture}: headContext, evidence) =>
  Evidence.missingPositionRequest(world, [capture.actor], evidence, Data.queryTiming)

let observedPoint = ({world, capture, query}: headContext, evidence) =>
  Evidence.sample(world, capture.actor, evidence, query)

let replaceHead = (heads: dict<Data.head>, id, head: Data.head) => {
  let next = Dict.copy(heads)
  next->Dict.set(id, head)
  next
}

let initialHead = ({state, capture} as context: headContext): decision<state> => {
  switch (capture.actor->Null.toOption, observedPoint(context, Data.recentHeading)) {
  | (Some(actor), Some(sample)) =>
    switch sample.heading {
    | None => {diagnostic: InsufficientEvidence}
    | Some(heading) =>
      let mechanics = state.heads->Dict.get(actor.id)->Option.mapOr([], head => head.mechanics)
      let head = {Data.position: Data.samplePoint(sample), mechanics}
      {
        state: {...state, heads: replaceHead(state.heads, actor.id, head)},
        alerts: [authoredAlert("global.direction." ++ oppositeCardinal(heading), ~options=info)],
      }
    }
  | _ => {diagnostic: InsufficientEvidence}
  }
}

let castPosition = (event: event): option<Compass.point> =>
  switch (event.x->Compass.measured, event.y->Compass.measured) {
  | (Some(x), Some(y)) => Some({x, y})
  | _ => None
  }

let requestFive = ({state, capture, event} as context: headContext) =>
  if (
    castPosition(event)->Option.isSome ||
      capture.actor->Null.toOption->Option.mapOr(false, actor => state.heads->Dict.has(actor.id))
  ) {
    None
  } else {
    request(context, Data.recentPosition)
  }

let castMechanic = (event: event) =>
  switch event.abilityId {
  | "7009" => Some("aoe")
  | "700A" => Some("donut")
  | _ => event.heading->Compass.measured->Option.map(oppositeCardinal)
  }

let safeDirection = (safe, options) =>
  safe->Option.mapOr([], corner => [
    authoredAlert("global.dir" ++ Data.cornerKey(corner), ~options),
  ])

let updateFive = ({state, event, capture} as context: headContext): decision<state> => {
  switch (capture.actor->Null.toOption, castMechanic(event)) {
  | (Some(actor), Some(mechanic)) =>
    let previous = state.heads->Dict.get(actor.id)
    let point = switch previous
    ->Option.map(head => head.position)
    ->Option.orElse(castPosition(event)) {
    | Some(_) as point => point
    | None => observedPoint(context, Data.recentPosition)->Option.map(Data.samplePoint)
    }
    switch point {
    | None => {diagnostic: InsufficientEvidence}
    | Some(position) =>
      let mechanics = previous->Option.mapOr([], head => head.mechanics)->Array.concat([mechanic])
      let heads = replaceHead(state.heads, actor.id, {position, mechanics})
      let length = mechanics->Array.length
      let complete =
        heads->Dict.valuesToArray->Array.every(head => head.mechanics->Array.length == length)
      let safe = complete ? resolveFive(heads, length - 1) : None
      {state: {...state, heads}, alerts: safeDirection(safe, info)}
    }
  | _ => {diagnostic: InsufficientEvidence}
  }
}

let rewindFive = ({state, event, world}: headContext): decision<state> => {
  let actor = world.actor(Some(event.targetId)).id
  let index = rewindStep->Map.get(event.count)
  switch (actor, index) {
  | (Some(id), Some(index)) =>
    let remembered =
      state.heads
      ->Dict.get(id)
      ->Option.flatMap(head =>
        head.mechanics
        ->Array.get(index)
        ->Option.map(mechanic => {Data.position: head.position, mechanics: [mechanic]})
      )
    switch remembered {
    | None => {diagnostic: InsufficientEvidence}
    | Some(head) =>
      let rewindHeads = replaceHead(state.rewindHeads, id, head)
      if rewindHeads->Dict.keysToArray->Array.length != 5 {
        {state: {...state, rewindHeads}}
      } else {
        {
          state: {...state, heads: Dict.make(), rewindHeads: Dict.make()},
          alerts: safeDirection(resolveFive(rewindHeads, 0), {durationMs: 5000.0}),
        }
      }
    }
  | _ => {diagnostic: InsufficientEvidence}
  }
}

let safeSix = (heads: dict<Data.head>) => {
  let covered = Set.make()
  heads
  ->Dict.valuesToArray
  ->Array.forEach(({position}: Data.head) => {
    let slot = if position.y == Data.center {
      position.x < Data.center ? "W" : "E"
    } else {
      position->Data.quadrant->Data.cornerKey
    }
    covered->Set.add(slot)->ignore
  })
  if covered->Set.size != 4 {
    []
  } else {
    let slots = sixHeadSlots->Array.filter(slot => !(covered->Set.has(slot)))
    switch (slots->Array.get(0), slots->Array.get(1)) {
    | (Some(first), Some(second)) => [
        authoredAlert(
          "sixHeadSafe",
          ~options={...info, values: dict{"first": first, "second": second}},
        ),
      ]
    | _ => []
    }
  }
}

let updateSix = ({state, capture} as context: headContext): decision<state> =>
  switch (capture.actor->Null.toOption, observedPoint(context, Data.recentPosition)) {
  | (Some(actor), Some(sample)) =>
    let heads = replaceHead(
      state.heads,
      actor.id,
      {position: Data.samplePoint(sample), mechanics: []},
    )
    if heads->Dict.keysToArray->Array.length != 4 {
      {state: {...state, heads}}
    } else {
      {state: {...state, heads: Dict.make(), headPhase: Null.null}, alerts: safeSix(heads)}
    }
  | _ => {diagnostic: InsufficientEvidence}
  }

let rules = [
  bindExecution({
    id: "head-phase",
    eventKind: ActionExecution,
    match: {abilityId: Many(["7007", "72B1"]), source: Data.boss},
    suppressMs: Fixed(1000.0),
    updateState: ({state, nowMs, event}: Data.castContext) => {
      ...state,
      headPhase: Null.make({
        Data.count: event.abilityId == "7007" ? 5 : 6,
        endsAt: nowMs +. 50000.0,
      }),
      heads: Dict.make(),
      rewindHeads: Dict.make(),
    },
  }),
  bindEffectPosition({
    id: "initial-five-head",
    eventKind: GainsEffect,
    match: {effectId: One("891"), target: Data.boss},
    condition: context => activePhase(context, 5),
    delayMs: Fixed(500.0),
    capture: (context: headContext) => captureHead(context, context.event.targetId),
    guard: context => ownsPhase(context, 5),
    request: context => request(context, Data.recentHeading),
    postRun: initialHead,
  }),
  bindPositionCast({
    id: "five-head-casts",
    eventKind: StartsUsing,
    match: {abilityId: Many(["6FFC", "7006", "7009", "700A"]), source: Data.boss},
    condition: context => activePhase(context, 5),
    capture: (context: headContext) => captureHead(context, context.event.sourceId),
    guard: context => ownsPhase(context, 5),
    request: requestFive,
    postRun: updateFive,
  }),
  bindEffect({
    id: "five-head-rewind",
    eventKind: GainsEffect,
    match: {effectId: One("808"), target: Data.boss},
    condition: context => activePhase(context, 5),
    postRun: rewindFive,
  }),
  bindPositionTether({
    id: "six-head-tether",
    eventKind: Tether,
    match: {id: Many(["00BD", "00B5"]), target: Data.boss},
    condition: context => activePhase(context, 6),
    delayMs: Fixed(500.0),
    capture: (context: headContext) => captureHead(context, context.event.sourceId),
    guard: context => ownsPhase(context, 6),
    request: context => request(context, Data.recentPosition),
    postRun: updateSix,
  }),
]
