open EncounterDefinition
module Fight = R8sState
module Compass = CompassGeometry
module Evidence = PositionEvidence
module Position = PositionQueryFields
module Actors = ActorPositionEvidence

type state = Fight.state
type context = Fight.context
type positioned = Fight.positioned
type heroCapture = {actor: Null.t<Evidence.reference>, earliest: float, heading?: float}
type hero = Fight.captured<heroCapture>
type tetherCapture = {you: bool}
type tether = Fight.captured<tetherCapture>
type region = {minX: float, maxX: float, minY: float, maxY: float, middleX: float, rightAbove: bool}
type headingSample = {heading: float, atMs: float}

let direction16 = CompassGeometry.direction16
let rotate16 = CompassGeometry.rotate16

let boss = Fight.boss
let fang = "Gleaming Fang"
let beamSignal: extraControlMatch = {category: One("0197"), param1: One("11D3")}
let fangPlatforms = [
  {
    minX: 95.0,
    maxX: 105.0,
    minY: 125.0,
    maxY: Float.Constants.positiveInfinity,
    middleX: 100.0,
    rightAbove: false,
  },
  {minX: 72.0, maxX: 77.0, minY: 103.0, maxY: 113.0, middleX: 75.0, rightAbove: false},
  {minX: 80.0, maxX: 89.0, minY: 75.0, maxY: 82.0, middleX: 85.0, rightAbove: true},
  {minX: 111.0, maxX: 120.0, minY: 75.0, maxY: 82.0, middleX: 115.0, rightAbove: true},
  {minX: 122.0, maxX: 128.0, minY: 103.0, maxY: 113.0, middleX: 125.0, rightAbove: false},
]
let baitDirections = [None, Some("NE"), Some("SE"), Some("SW"), Some("NW")]
let steps = Map.fromArray([("SE", ["NE", "NW", "SW"]), ("SW", ["NW", "NE", "SE"])])
let clockwiseOrder = ["Donut", "In", "Out", "In", "Sides"]
let counterOrder = ["Donut", "Sides", "In", "Out", "In"]
let freshness: Evidence.options = {maxAgeMs: 1000.0}

let platform = (x, y) =>
  if x > 90.0 && x < 108.0 && y > 107.0 {
    Some(0)
  } else if x <= 92.0 && y > 95.0 {
    Some(1)
  } else if y <= 95.0 {
    Some(x <= 100.0 ? 2 : 3)
  } else if x >= 109.0 && y > 95.0 {
    Some(4)
  } else {
    None
  }

let readPoint = (world: Fight.world, id, query) =>
  switch Evidence.inspect(
    Fight.evidenceWorld(world),
    id->Option.map(id => Evidence.Id(id)),
    freshness,
    query,
  ) {
  | Evidence.Available({sample}) => Some(sample)
  | Evidence.Missing(_) => None
  }

let requestPoints = (world, ids) => {
  let actorIds = ids->Array.filterMap(id => id)->Set.fromArray->Set.values->Array.fromIterator

  // Cached positions can expire before a partial lookup returns.
  if actorIds->Array.some(id => readPoint(world, Some(id), None)->Option.isNone) {
    Some(Position.actors({actorIds, maxAgeMs: 1000.0, timeoutMs: 1000.0}))
  } else {
    None
  }
}

let localPlatform = (world: Fight.world, query) =>
  readPoint(world, world.player.id, query)->Option.flatMap(point => platform(point.x, point.y))
let baitDirection = (world, query) =>
  localPlatform(world, query)->Option.flatMap(index =>
    baitDirections->Array.get(index)->Option.flatMap(dir => dir)
  )

let beamSide = (ids, index, world, query) =>
  switch index->Option.flatMap(index => fangPlatforms->Array.get(index)) {
  | None => None
  | Some(region) =>
    let positions = ids->Array.filterMap(id => readPoint(world, Some(id), query))
    if positions->Array.length != ids->Array.length {
      None
    } else {
      let point =
        positions->Array.find(point =>
          point.x > region.minX &&
          point.x < region.maxX &&
          point.y > region.minY &&
          point.y < region.maxY
        )
      switch point {
      | Some(point) if point.x != region.middleX =>
        Some(point.x > region.middleX == region.rightAbove ? "Right" : "Left")
      | _ => None
      }
    }
  }

let circuitStep = (clock, playerPlatform, donut, count) => {
  let clockwise = clock == "CW"
  let index = clockwise ? donut + count : count - donut
  let order = clockwise ? clockwiseOrder : counterOrder
  order->Array.get(mod(index - playerPlatform + 10, 5))->Option.getOr("Unknown")
}

let twofoldCall = (you, dir, bait) => {
  let key = you ? "passTether" : bait == Some(dir) ? "baitNear" : "tetherDirection"
  authoredAlert(key, ~options={...info, values: dict{"dir": dir}})
}

let markUv = ({state}: context): decision<state> => {
  state: {...state, uv: true},
  alerts: [authoredAlert("uvTarget", ~options=info)],
}

let newBeam = ({state, event}: context) =>
  state.phase == "two" && state.beams->Array.length < 5 && !(state.beams->Array.includes(event.id))
let rememberBeam = ({state, event}: context) => {
  ...state,
  beams: state.beams->Array.concat([event.id]),
}
let beamsReady = ({state}: positioned) => state.phase == "two" && state.beams->Array.length == 5
let lastBeam = (context: positioned) =>
  beamsReady(context) && context.state.beams->Array.get(4) == Some(context.event.id)
let beamDelay = ({state}: positioned) => state.uv ? 3000.0 : 0.0
let requestBeams = ({state, world}: positioned) =>
  requestPoints(world, [world.player.id]->Array.concat(state.beams->Array.map(id => Some(id))))
let warnBeam = (context: positioned): decision<state> => {
  let {state, world} = context
  let next = {...state, uv: false, beams: []}
  switch beamSide(state.beams, localPlatform(world, context.query), world, context.query) {
  | Some(side) => {
      state: next,
      alerts: [authoredAlert(side == "Left" ? "global.goLeft" : "global.goRight", ~options=info)],
    }
  | None => {state: next, diagnostic: InsufficientEvidence}
  }
}

let rememberHero = ({state, event}: context) => {
  ...state,
  hero: Null.make(event.abilityId == "A463" ? "Out" : "In"),
}

// The sampled casts retained facing from at most 91 ms before cast start.
let heroHeadingLeadMs = 100.0
let heroHeading = (world: Fight.world, id, earliest): option<headingSample> =>
  switch Actors.observed(world.actorPosition, id, 1000.0) {
  | Some(sample) if sample.elapsedMs >= earliest =>
    sample.event.heading->Option.map(heading => {heading, atMs: sample.elapsedMs})
  | _ => None
  }
let captureHero = ({event, world, nowMs}: hero): heroCapture => {
  let earliest = Math.max(0.0, nowMs -. heroHeadingLeadMs)
  let actor = world.actor(Some(event.sourceId)).reference
  switch heroHeading(world, event.sourceId, earliest) {
  | Some(sample) => {actor, earliest, heading: sample.heading}
  | None => {actor, earliest}
  }
}
let sameHero = ({event, world, capture}: hero) =>
  world.actor(Some(event.sourceId)).matchesReference(capture.actor)
let requestHero = ({event, world, capture}: hero) =>
  if (
    capture.heading->Option.isSome ||
      heroHeading(world, event.sourceId, capture.earliest)->Option.isSome
  ) {
    None
  } else {
    Some(
      Position.actors({
        actorIds: [event.sourceId],
        maxAgeMs: 1000.0,
        timeoutMs: 1000.0,
        notBeforeMs: capture.earliest,
        required: [Heading],
      }),
    )
  }
let warnHero = (input: hero): decision<state> => {
  let {event, state, world, capture} = input
  let earliest = capture.earliest
  let observed = heroHeading(world, event.sourceId, earliest)
  let answer =
    Position.positions(input.query)->Option.flatMap(positions =>
      positions->Array.find(point => world.actor(Some(event.sourceId)).matches(point.actorId))
    )
  let heading = switch answer {
  | Some(answer) if answer.sampledAtMs >= earliest && answer.heading->Option.isSome =>
    answer.heading
  | _ => capture.heading
  }
  let answerAtMs = answer->Option.mapOr(earliest, point => point.sampledAtMs)
  let heading = switch observed {
  | Some(observed) if heading->Option.isNone || observed.atMs >= answerAtMs =>
    Some(observed.heading)
  | _ => heading
  }
  switch heading {
  | Some(heading) =>
    let dir = rotate16(
      direction16(Compass.headingBearingRadians(heading)),
      event.abilityId == "A45F" ? -4.0 : 4.0,
    )
    let move = state.hero->Null.toOption->Option.getOr("Unknown")
    {alerts: [authoredAlert("hero", ~options={...info, values: dict{"move": move, "dir": dir}})]}
  | None => {diagnostic: InsufficientEvidence}
  }
}

let trackingTethers = ({state}: context) => state.phase == "twofold"
let rememberTarget = (context: context) => {
  ...context.state,
  twofold: {...context.state.twofold, you: Null.make(Fight.personal(context))},
}
let captureStart = ({event, world}: tether): tetherCapture => {
  you: world.player.matches(event.targetId),
}
let capturePass = ({state}: tether): tetherCapture => {
  you: state.twofold.you->Null.toOption == Some(true),
}
let inTwofold = ({state}: tether) => state.phase == "twofold"
let firstTether = (context: tether) =>
  inTwofold(context) && context.state.twofold.you->Null.toOption->Option.isNone
let twofoldActive = (context: tether) => inTwofold(context) && context.state.twofold.wave < 3
let requestTarget = ({event, world}: tether) => requestPoints(world, [Some(event.targetId)])
let requestPlayer = ({world}: tether) => requestPoints(world, [world.player.id])

let warnTwofold = (context: tether): decision<state> => {
  let {event, state, world, capture} = context
  switch readPoint(world, Some(event.targetId), context.query) {
  | Some(target) =>
    let dir = target.x > 100.0 ? "SE" : "SW"
    let you = capture.you
    let warning =
      you && target.y >= 94.0
        ? authoredAlert("tetherYou", ~options=info)
        : twofoldCall(you, dir, baitDirection(world, context.query))
    {state: {...state, twofold: {...state.twofold, side: Null.make(dir)}}, alerts: [warning]}
  | None => {diagnostic: InsufficientEvidence}
  }
}

let warnPass = (context: tether): decision<state> => {
  let {state, world, capture} = context
  let next = {...state, twofold: {...state.twofold, wave: state.twofold.wave + 1}}
  let dir =
    state.twofold.side
    ->Null.toOption
    ->Option.flatMap(side =>
      steps->Map.get(side)->Option.flatMap(directions => directions->Array.get(state.twofold.wave))
    )
  switch dir {
  | Some(dir) => {
      state: next,
      alerts: [twofoldCall(capture.you, dir, baitDirection(world, context.query))],
    }
  | None => {state: next, diagnostic: InsufficientEvidence}
  }
}

let rememberClock = ({state, event}: context) => {
  ...state,
  circuitClock: Null.make(event.markerId == "01F5" ? "CW" : "CCW"),
}
let championOrder = ({state}: Fight.extra) => state.phase == "champion"
let requestOrder = ({world}: Fight.extra) => requestPoints(world, [world.player.id])

let warnCircuit = (context: Fight.extra): decision<state> => {
  let {state, event, world} = context
  switch (
    state.circuitClock->Null.toOption,
    platform(event.x, event.y),
    localPlatform(world, context.query),
  ) {
  | (Some(clock), Some(start), Some(current)) =>
    let values = dict{"clock": clock}
    [0, 1, 2, 3, 4]->Array.forEach(index =>
      values->Dict.set("m" ++ Int.toString(index + 1), circuitStep(clock, current, start, index))
    )
    {
      state: {
        ...state,
        circuit: Null.make({Fight.start, platform: Null.make(current), wave: 0}),
      },
      alerts: [authoredAlert("circuit", ~options={...info, values})],
    }
  | _ => {diagnostic: InsufficientEvidence}
  }
}

let newBarrage = ({state, event}: context) =>
  state.phase == "champion" &&
  state.barrage->Array.length < 5 &&
  !(state.barrage->Array.includes(event.sourceId))
let rememberBarrage = ({state, event}: context) => {
  ...state,
  barrage: state.barrage->Array.concat([event.sourceId]),
}
let inChampion = ({state}: positioned) => state.phase == "champion"
let barrageReady = (context: positioned) =>
  inChampion(context) &&
  context.state.barrage->Array.length == 5 &&
  context.state.barrage->Array.get(4) == Some(context.event.sourceId)
let requestBarrage = ({state, world}: positioned) =>
  requestPoints(world, [world.player.id]->Array.concat(state.barrage->Array.map(id => Some(id))))
let warnBarrage = (context: positioned): decision<state> => {
  let {state, world} = context
  let current = localPlatform(world, context.query)
  let side = beamSide(state.barrage, current, world, context.query)
  // A missed platform costs the next step. Keep the order and advance the wave.
  let next = {
    ...state,
    barrage: [],
    circuit: state.circuit->Null.map(order => {
      ...order,
      platform: current->Null.fromOption,
      wave: order.wave + 1,
    }),
  }
  let prior =
    state.circuit
    ->Null.toOption
    ->Option.flatMap(order =>
      order.platform->Null.toOption->Option.map(previous => (order, previous))
    )
  switch (side, state.circuitClock->Null.toOption, prior) {
  | (Some(side), Some(clock), Some((order, previous))) =>
    let mechanic = circuitStep(clock, previous, order.start, order.wave)
    let alert =
      mechanic == "Sides"
        ? authoredAlert(side == "Left" ? "leftSide" : "rightSide", ~options=info)
        : authoredAlert(
            "circuitStep",
            ~options={...info, values: dict{"side": side, "mechanic": mechanic}},
          )
    {state: next, alerts: [alert]}
  | _ => {state: next, diagnostic: InsufficientEvidence}
  }
}

let twofoldLink: tetherMatch = {id: One("0054")}
let barrageCast: castMatch = {abilityId: One("A476"), source: fang}
let rules = [
  bindMarker({
    id: "uv-target",
    eventKind: HeadMarker,
    match: {markerId: One("000E")},
    condition: Fight.personal,
    postRun: markUv,
  }),
  bindExtraControl({
    id: "beam-collect",
    eventKind: ActorControlExtra,
    match: beamSignal,
    condition: newBeam,
    updateState: rememberBeam,
  }),
  bindExtraPosition({
    id: "beam-side",
    eventKind: ActorControlExtra,
    match: beamSignal,
    condition: lastBeam,
    suppressMs: Fixed(1000.0),
    delayMs: Computed(beamDelay),
    guard: beamsReady,
    request: requestBeams,
    postRun: warnBeam,
  }),
  bindAbility({
    id: "hero-fang",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A463", "A464"]), source: fang},
    updateState: rememberHero,
  }),
  bindPositionCast({
    id: "hero-blow",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A45F", "A461"]), source: boss},
    delayMs: Fixed(300.0),
    capture: captureHero,
    guard: sameHero,
    request: requestHero,
    postRun: warnHero,
  }),
  // Check for the first tether before twofold-target records its owner.
  bindPositionTether({
    id: "twofold-start",
    eventKind: Tether,
    match: twofoldLink,
    condition: firstTether,
    task: {cancelOn: R8sPhases.cancelPhaseWork},
    capture: captureStart,
    guard: inTwofold,
    request: requestTarget,
    postRun: warnTwofold,
  }),
  bindTether({
    id: "twofold-target",
    eventKind: Tether,
    match: twofoldLink,
    condition: trackingTethers,
    updateState: rememberTarget,
  }),
  bindPositionExecution({
    id: "twofold-pass",
    eventKind: ActionExecution,
    match: {abilityId: One("A472"), source: boss},
    condition: twofoldActive,
    suppressMs: Fixed(1000.0),
    capture: capturePass,
    task: {cancelOn: R8sPhases.cancelPhaseWork},
    guard: inTwofold,
    request: requestPlayer,
    postRun: warnPass,
  }),
  bindMarker({
    id: "circuit-clock",
    eventKind: HeadMarker,
    match: {markerId: Many(["01F5", "01F6"])},
    updateState: rememberClock,
  }),
  bindPositionCastExtra({
    id: "circuit-order",
    eventKind: StartsUsingExtra,
    match: {id: One("A47A")},
    delayMs: Fixed(100.0),
    task: {cancelOn: R8sPhases.cancelCircuit},
    guard: championOrder,
    request: requestOrder,
    postRun: warnCircuit,
  }),
  bindAbility({
    id: "circuit-barrage-collect",
    eventKind: StartsUsing,
    match: barrageCast,
    condition: newBarrage,
    updateState: rememberBarrage,
  }),
  bindPositionCast({
    id: "circuit-barrage",
    eventKind: StartsUsing,
    match: barrageCast,
    condition: barrageReady,
    suppressMs: Fixed(1000.0),
    task: {cancelOn: R8sPhases.cancelCircuit},
    guard: inChampion,
    request: requestBarrage,
    postRun: warnBarrage,
  }),
]
