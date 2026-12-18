open EncounterDefinition
module Fight = HowlingBladeSavageState
module Compass = CompassGeometry
module Evidence = PositionEvidence
module Actors = ActorPositionEvidence
module Query = PositionQueryFields

type state = Fight.state
type context = Fight.context
type landingCapture = {actor: Null.t<Evidence.reference>, castEnd: float}
type crossingCapture = {actors: array<Null.t<Evidence.reference>>}
type landing = Fight.captured<landingCapture>
type crossing = Fight.captured<crossingCapture>
type gale = Fight.positioned

let direction8 = CompassGeometry.direction8
let direction16 = CompassGeometry.direction16
let rotate8 = CompassGeometry.rotate8
let rotate16 = CompassGeometry.rotate16
let boss = Fight.boss
let reign = ["A911", "A912", "A913", "A914"]
let inside = id => id == "A911" || id == "A912"
let info = {severity: Info}
let direction = point => Compass.bearingRadians(Fight.center, point)->Option.map(direction8)
let diagonal = dir => ["NE", "NW", "SE", "SW"]->Array.includes(dir)
let nearTower = value => Math.abs(value -. 93.0) <= 1.0 || Math.abs(value -. 107.0) <= 1.0
let control: extraControlMatch = {category: One("0197"), param1: One("11D1")}
let queryTiming: Evidence.timing = {maxAgeMs: 1000.0, timeoutMs: 1000.0}

let safeCorner = (point: Evidence.sample, state: state) =>
  switch state.diagonal->Null.toOption {
  | None => None
  | Some(diagonal) =>
    let axis = switch state.towerAxis->Null.toOption {
    | None if point.y > 99.0 && point.y < 100.0 => Some("NS")
    | None if point.x > 99.0 && point.x < 101.0 => Some("EW")
    | axis => axis
    }
    switch axis {
    | Some("EW") if point.y != 100.0 =>
      Some(diagonal == "SENW" ? point.y < 100.0 ? "NW" : "SE" : point.y < 100.0 ? "NE" : "SW")
    | Some("NS") if point.x != 100.0 =>
      Some(diagonal == "SENW" ? point.x < 100.0 ? "NW" : "SE" : point.x > 100.0 ? "NE" : "SW")
    | _ => None
    }
  }

let reignNote = ({event}: context): decision<state> => {
  alerts: [authoredAlert(inside(event.abilityId) ? "inLater" : "outLater", ~options=info)],
}
let captureLanding = ({event, world, nowMs}: landing): landingCapture => {
  actor: world.actor(Some(event.sourceId)).reference,
  castEnd: nowMs +. event.castTimeMs,
}
let landingDelay = ({event}: landing) => event.castTimeMs +. 1200.0
let sameLanding = ({event, world, capture}: landing) =>
  world.actor(Some(event.sourceId)).matchesReference(capture.actor)
let requestLanding = ({world, capture}: landing) =>
  Evidence.missingPositionRequest(
    Fight.evidenceWorld(world),
    [capture.actor],
    {maxAgeMs: 1200.0, notBeforeMs: capture.castEnd, required: "heading"},
    queryTiming,
  )

let warnLanding = (context: landing): decision<state> => {
  let {event, world, capture} = context
  let evidence = Evidence.inspect(
    Fight.evidenceWorld(world),
    Some(Evidence.Id(event.sourceId)),
    {maxAgeMs: 2200.0, notBeforeMs: capture.castEnd, required: "heading"},
    context.query,
  )
  switch evidence {
  | Evidence.Missing({reason}) => {diagnostic: missingPosition(reason)}
  | Evidence.Available({sample}) =>
    switch sample.heading {
    | Some(heading) =>
      let inward = inside(event.abilityId)
      let dir = rotate16(direction16(Compass.headingBearingRadians(heading)), inward ? 8.0 : 0.0)
      {
        alerts: [
          authoredAlert(
            inward ? "inDirection" : "outDirection",
            ~options={...info, values: dict{"dir": dir}},
          ),
        ],
      }
    | None => {diagnostic: PositionHeadingMissing}
    }
  }
}

let warnDecay = ({event, state}: context): decision<state> => {
  let next = {...state, decayCount: state.decayCount + 1}
  switch (Compass.measured(event.x), Compass.measured(event.y)) {
  | (Some(x), Some(y)) if next.decayCount == 2 =>
    switch direction({x, y}) {
    | Some(dir) if diagonal(dir) =>
      let key = dir == "NE" || dir == "SW" ? "clockwise" : "counterclockwise"
      {state: next, alerts: [authoredAlert(key, ~options={...info, durationMs: 6000.0})]}
    | _ => {state: next, diagnostic: InsufficientEvidence}
    }
  | _ => {state: next}
  }
}

let countGale = (context: context) => {
  let state = context.state
  {
    ...state,
    galeCount: state.galeCount + 1,
    galePersonal: state.galePersonal || Fight.personal(context),
  }
}
let personalGale = ({event, world}: gale) => world.player.matches(event.targetId)
let requestGale = ({event, world}: gale) =>
  if Actors.available(world.actorPosition, event.sourceId, 2000.0)->Option.isSome {
    None
  } else {
    Some(
      Query.actors({
        actorIds: [event.sourceId],
        maxAgeMs: queryTiming.maxAgeMs,
        timeoutMs: queryTiming.timeoutMs,
      }),
    )
  }

let warnGale = (context: gale): decision<state> => {
  let {event, world} = context
  let observed = Actors.available(world.actorPosition, event.sourceId, 2000.0)
  let point =
    Query.positions(context.query)->Option.flatMap(positions =>
      positions->Array.find(sample => world.actor(Some(event.sourceId)).matches(sample.actorId))
    )
  let position = switch point {
  | Some(point) => Some({Compass.x: point.x, y: point.y})
  | None => observed->Option.map(position => {Compass.x: position.x, y: position.y})
  }
  switch position->Option.flatMap(direction) {
  | Some(dir) => {
      alerts: [
        authoredAlert("galeTether", ~options={...info, values: dict{"dir": rotate8(dir, 4.0)}}),
      ],
    }
  | None => {diagnostic: InsufficientEvidence}
  }
}

let galeTowers = ({state}: context) => state.galeCount == 4 && !state.galePersonal

let warnTowerfall = ({event, state}: Fight.extra): decision<state> => {
  let heading = direction8(Compass.headingBearingRadians(event.heading))
  let axis = if nearTower(event.x) {
    Some("EW")
  } else if nearTower(event.y) {
    Some("NS")
  } else {
    None
  }
  let towerAxis = axis->Null.fromOption
  if !diagonal(heading) {
    {state: {...state, towerAxis, diagonal: Null.null}, diagnostic: InsufficientEvidence}
  } else {
    let first = heading == "NE" || heading == "SW" ? "SE" : "NE"
    let second = rotate8(first, 4.0)
    let diagonal = Null.make(first == "SE" ? "SENW" : "NESW")
    {
      state: {...state, towerAxis, diagonal},
      alerts: [
        authoredAlert(
          "towerfall",
          ~options={...info, durationMs: 15000.0, values: dict{"first": first, "second": second}},
        ),
      ],
    }
  }
}

let collectCrossing = ({state, event}: context) =>
  state.phase == "one" &&
  state.crossing->Array.length < 2 &&
  !(state.crossing->Array.includes(event.id))
let rememberCrossing = ({event, state}: context) => {
  ...state,
  crossing: state.crossing->Array.concat([event.id]),
}
let readyCrossing = ({state, event}: crossing) =>
  state.phase == "one" &&
  state.crossing->Array.length == 2 &&
  state.crossing->Array.get(1) == Some(event.id)
let captureCrossing = ({state, world}: crossing): crossingCapture => {
  actors: state.crossing->Array.map(id => world.actor(Some(id)).reference),
}
let currentCrossing = ({state, world, capture}: crossing) =>
  state.phase == "one" &&
    capture.actors->Array.every(actor =>
      actor
      ->Null.toOption
      ->Option.mapOr(false, reference => world.actor(Some(reference.id)).matchesReference(actor))
    )
let requestCrossing = ({world, capture}: crossing) =>
  Evidence.missingPositionRequest(
    Fight.evidenceWorld(world),
    capture.actors,
    {maxAgeMs: 2000.0, required: "heading"},
    queryTiming,
  )

let warnCrossing = (context: crossing): decision<state> => {
  let {state, world} = context
  let points = state.crossing->Array.filterMap(id =>
    switch Evidence.inspect(
      Fight.evidenceWorld(world),
      Some(Evidence.Id(id)),
      {maxAgeMs: 3000.0, required: "heading"},
      context.query,
    ) {
    | Evidence.Available({sample}) => Some(sample)
    | Evidence.Missing(_) => None
    }
  )
  let fangs =
    points->Array.filter((point: Evidence.sample) =>
      point.heading->Option.mapOr(false, heading =>
        diagonal(direction8(Compass.headingBearingRadians(heading)))
      )
    )
  switch fangs {
  | [fang] if points->Array.length == 2 =>
    switch safeCorner(fang, state) {
    | Some(dir) => {
        alerts: [authoredAlert("direction", ~options={...info, values: dict{"dir": dir}})],
      }
    | None => {diagnostic: InsufficientEvidence}
    }
  | _ => {diagnostic: InsufficientEvidence}
  }
}

let rules = [
  bindAbility({
    id: "reign-later",
    eventKind: StartsUsing,
    match: {abilityId: Many(reign), source: boss},
    postRun: reignNote,
  }),
  bindPositionCast({
    id: "reign-landing",
    eventKind: StartsUsing,
    match: {abilityId: Many(reign), source: boss},
    capture: captureLanding,
    delayMs: Computed(landingDelay),
    guard: sameLanding,
    request: requestLanding,
    postRun: warnLanding,
  }),
  bindAbility({
    id: "decay",
    eventKind: StartsUsing,
    match: {abilityId: One("A3B4"), source: "Wolf of Wind"},
    postRun: warnDecay,
  }),
  bindTether({
    id: "gale-count",
    eventKind: Tether,
    match: {id: One("0039")},
    updateState: countGale,
  }),
  bindPositionTether({
    id: "gale-tether",
    eventKind: Tether,
    match: {id: One("0039")},
    condition: personalGale,
    request: requestGale,
    postRun: warnGale,
  }),
  bindTether({
    id: "gale-towers",
    eventKind: Tether,
    match: {id: One("0039")},
    condition: galeTowers,
    alert: authoredAlert("galeTowers", ~options=info),
  }),
  bindCastExtra({
    id: "towerfall",
    eventKind: StartsUsingExtra,
    match: {id: One("A3C5")},
    suppressMs: Fixed(1000.0),
    postRun: warnTowerfall,
  }),
  bindExtraControl({
    id: "crossing-collect",
    eventKind: ActorControlExtra,
    match: control,
    condition: collectCrossing,
    updateState: rememberCrossing,
  }),
  bindExtraPosition({
    id: "crossing-safe",
    eventKind: ActorControlExtra,
    match: control,
    condition: readyCrossing,
    suppressMs: Fixed(1000.0),
    capture: captureCrossing,
    guard: currentCrossing,
    request: requestCrossing,
    postRun: warnCrossing,
  }),
]
