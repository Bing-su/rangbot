open EncounterDefinition
module Fight = HephaistosSavageState
module Evidence = Fight.Evidence
module Compass = Fight.Compass
type state = Fight.state
type event = Fight.event
let source = Fight.source
let evidence = Fight.evidence
let motionLabel = Fight.motionLabel
module Position = PositionQueryFields

type observed = {state: state, event: event, world: Evidence.world, nowMs: float}
type actorCapture = {actor: Null.t<Evidence.reference>, receivedAtMs: float}
type ventCapture = {actors: array<Evidence.reference>, sampleFromMs: float}
type torchCapture = {sampleFromMs: float}
type spatial<'capture> = {...observed, capture: 'capture, query?: Position.outcome}

let direction8 = CompassGeometry.direction8
let rotate8 = CompassGeometry.rotate8

let info = {severity: Info}
let torchLanes = [
  "cornerNW",
  "cornerNE",
  "cornerSE",
  "cornerSW",
  "outsideNorth",
  "insideNorth",
  "outsideWest",
  "insideWest",
  "outsideEast",
  "insideEast",
  "outsideSouth",
  "insideSouth",
]
let blockedLanes = [
  ["cornerNW"],
  ["outsideNorth"],
  ["outsideNorth"],
  ["cornerNE"],
  ["outsideWest"],
  ["insideWest", "insideNorth"],
  ["insideEast", "insideNorth"],
  ["outsideEast"],
  ["outsideWest"],
  ["insideWest", "insideSouth"],
  ["insideEast", "insideSouth"],
  ["outsideEast"],
  ["cornerSW"],
  ["outsideSouth"],
  ["outsideSouth"],
  ["cornerSE"],
]

let torchCell = (position: Evidence.sample) => {
  let column = Math.round((position.x -. 85.0) /. 10.0)
  let row = Math.round((position.y -. 85.0) /. 10.0)
  if (
    column < 0.0 ||
    column > 3.0 ||
    row < 0.0 ||
    row > 3.0 ||
    Math.abs(position.x -. (85.0 +. column *. 10.0)) > 2.0 ||
    Math.abs(position.y -. (85.0 +. row *. 10.0)) > 2.0
  ) {
    None
  } else {
    Some(Float.toInt(row *. 4.0 +. column))
  }
}

let torchSafety = positions => {
  let blocked = Set.make()
  let measured = positions->Array.every(position =>
    switch position
    ->Option.flatMap(torchCell)
    ->Option.flatMap(cell => blockedLanes->Array.get(cell)) {
    | Some(lanes) =>
      lanes->Array.forEach(lane => blocked->Set.add(lane))
      true
    | None => false
    }
  )
  measured ? torchLanes->Array.filter(lane => !(blocked->Set.has(lane))) : []
}

let torchAlert = lanes =>
  switch lanes {
  | [_, _, _, _] if lanes->Array.every(lane => lane->String.startsWith("inside")) =>
    Some(authoredAlert("insideSquare"))
  | [lane] => Some(authoredAlert("torch." ++ lane))
  | [dir1, dir2] =>
    Some(authoredAlert("torchPair", ~options={values: dict{"dir1": dir1, "dir2": dir2}}))
  | _ => None
  }

let ventDestinations = Map.fromArray([
  ("NW:E", "NE"),
  ("SE:N", "NE"),
  ("SW:NE", "NE"),
  ("NE:S", "SE"),
  ("SW:E", "SE"),
  ("NW:SE", "SE"),
  ("SE:W", "SW"),
  ("NE:SW", "SW"),
  ("NW:S", "SW"),
  ("SW:N", "NW"),
  ("NE:W", "NW"),
  ("SE:NW", "NW"),
])
let adjacentVents = Map.fromArray([("NE:NW", "S"), ("NE:SE", "W"), ("SE:SW", "N"), ("SW:NW", "E")])
let ventOrder = ["NE", "SE", "SW", "NW"]

let ventAlert = blocked => {
  let ordered = ventOrder->Array.filter(direction => blocked->Array.includes(Some(direction)))
  switch (ordered->Array.get(0), ordered->Array.get(1)) {
  | (Some(first), Some(second)) =>
    let alert = switch adjacentVents->Map.get(first ++ ":" ++ second) {
    | Some(dir) => authoredAlert("ventSafe", ~options={values: dict{"dir": dir}})
    | None =>
      authoredAlert(
        "ventPair",
        ~options={values: dict{"dir1": rotate8(first, -2.0), "dir2": rotate8(second, -2.0)}},
      )
    }
    Some(alert)
  | _ => None
  }
}

type axis = X | Y
let cloneSafe = [
  (X, 100.0, "gorgospit.east-west"),
  (Y, 100.0, "gorgospit.north-south"),
  (X, 90.0, "gorgospit.east"),
  (X, 110.0, "gorgospit.west"),
  (Y, 90.0, "gorgospit.south"),
  (Y, 110.0, "gorgospit.north"),
]
let footfallsTorchSides = Map.fromArray([
  ("cornerNE,cornerSE,outsideEast", "E"),
  ("cornerNW,cornerSW,outsideWest", "W"),
])

let octant = (position: Evidence.sample) =>
  HephaistosSavageSnakes.octant({x: position.x, y: position.y})
let facing = heading => direction8(Compass.headingBearingRadians(heading))
let inDoor = ({state}: spatial<'capture>) => !state.final

let sourceActor = (world: Evidence.world, event: event) =>
  world.actor(Some(event.sourceId)).reference

let rememberTorch = ({state, event, world}: observed) =>
  switch sourceActor(world, event)->Null.toOption {
  | Some(actor) if !(state.torches->Array.some(torch => torch.id == actor.id)) => {
      ...state,
      torches: state.torches->Array.concat([actor]),
    }
  | _ => state
  }

let rememberVents = ({state, event, world}: observed, kind) => {
  let vents = state.ventKind->Null.toOption == Some(kind) ? state.vents : []
  switch sourceActor(world, event)->Null.toOption {
  | Some(actor) if !(vents->Array.some(vent => vent.id == actor.id)) => {
      ...state,
      ventKind: Null.make(kind),
      vents: vents->Array.concat([actor]),
    }
  | _ => state
  }
}
let rememberInitial = context => rememberVents(context, Fight.Initial)
let rememberLater = context => rememberVents(context, Fight.Later)

let request = (actorIds, notBeforeMs) =>
  Position.actors({
    actorIds,
    notBeforeMs,
    maxAgeMs: evidence.maxAgeMs,
    timeoutMs: 500.0,
  })
let requestActors = (actors: array<Evidence.reference>, notBeforeMs) =>
  request(actors->Array.map(actor => actor.id), notBeforeMs)

let actorCapture = ({event, world, nowMs}: spatial<actorCapture>): actorCapture => {
  actor: sourceActor(world, event),
  receivedAtMs: nowMs,
}
let requestActor = (capture: actorCapture, at) =>
  capture.actor->Null.toOption->Option.map(actor => request([actor.id], at))
let requestLatest = ({capture}: spatial<actorCapture>) =>
  requestActor(capture, capture.receivedAtMs)
let requestAfterDelay = ({capture, nowMs}: spatial<actorCapture>) => requestActor(capture, nowMs)
let sampleActor = (context: spatial<actorCapture>, notBeforeMs, ~required=?) =>
  Evidence.sample(
    context.world,
    context.capture.actor,
    {...evidence, notBeforeMs, ?required},
    context.query,
  )

let warnQuadruped = (context: spatial<actorCapture>): decision<state> => {
  let motion = context.event.abilityId == "7A05" ? Fight.Crush : Fight.Impact
  let key = "quadruped." ++ motionLabel(motion)
  let heading =
    sampleActor(
      context,
      context.capture.receivedAtMs,
      ~required="heading",
    )->Option.flatMap((sample: Evidence.sample) => sample.heading)
  let alert = switch heading->Option.map(facing) {
  | Some(facing) if facing == "N" || facing == "S" =>
    let dir = motion == Fight.Crush ? rotate8(facing, 4.0) : facing
    authoredAlert(key ++ "-dir", ~options={...info, values: dict{"dir": dir}})
  | _ => authoredAlert(key, ~options=info)
  }
  {alerts: [alert]}
}

let beforeFlare = ({state}: spatial<actorCapture>) => state.flareTargets->Array.length == 0
let warnFirstClone = (context: spatial<actorCapture>): decision<state> =>
  switch sampleActor(context, context.capture.receivedAtMs +. 300.0)->Option.flatMap(octant) {
  | Some("N" | "S") => {alerts: [authoredAlert("cloneEastWest")]}
  | Some("E" | "W") => {alerts: [authoredAlert("cloneNorthSouth")]}
  | _ => {}
  }

let inGorgospit = ({state}: spatial<actorCapture>) => state.gorgospit
let warnGorgospit = (context: spatial<actorCapture>): decision<state> => {
  let safe = sampleActor(context, context.capture.receivedAtMs)->Option.flatMap(position =>
    cloneSafe->Array.find(((axis, coordinate, _)) => {
      let value = axis == X ? position.x : position.y
      Math.abs(value -. coordinate) < 3.0
    })
  )
  {alerts: safe->Option.mapOr([], ((_, _, key)) => [authoredAlert(key)])}
}

let captureVents = ({state, nowMs}: spatial<ventCapture>): ventCapture => {
  actors: state.vents,
  sampleFromMs: nowMs +. 500.0,
}
let requestVents = ({capture}: spatial<ventCapture>) => Some(
  requestActors(capture.actors, capture.sampleFromMs),
)
let twoVents = ({state}: spatial<ventCapture>) => state.vents->Array.length == 2

let resolveVents = (context: spatial<ventCapture>, later): decision<state> => {
  let {state, capture, world} = context
  let options = {...evidence, notBeforeMs: capture.sampleFromMs}
  let blocked = capture.actors->Array.map(actor =>
    switch Evidence.sample(world, Null.make(actor), options, context.query) {
    | None => None
    | Some(sample) =>
      let origin = octant(sample)
      if later {
        switch (origin, sample.heading) {
        | (Some(origin), Some(heading)) =>
          ventDestinations->Map.get(origin ++ ":" ++ facing(heading))
        | _ => None
        }
      } else {
        origin
      }
    }
  )
  {
    state: {...state, vents: [], ventKind: Null.null},
    alerts: ventAlert(blocked)->Option.mapOr([], alert => [alert]),
  }
}

let vent = (id, eventKind, abilityId, ~later) =>
  bindPositionCast({
    id,
    eventKind,
    match: {abilityId: abilityId},
    condition: twoVents,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(1000.0),
    guard: inDoor,
    capture: captureVents,
    request: requestVents,
    postRun: context => resolveVents(context, later),
  })
let initialVents = vent("vent-initial-safe", StartsUsing, One("7925"), ~later=false)
let laterVents = vent("vent-later-safe", ActionEffect, Many(["7923", "7924"]), ~later=true)

let captureTorches = ({nowMs}: spatial<torchCapture>): torchCapture => {
  sampleFromMs: nowMs +. 500.0,
}
let requestTorches = ({state, capture}: spatial<torchCapture>) =>
  state.torches->Array.length == 0 ? None : Some(requestActors(state.torches, capture.sampleFromMs))

let warnTorches = (context: spatial<torchCapture>): decision<state> => {
  let {state, capture, world} = context
  let options = {...evidence, notBeforeMs: capture.sampleFromMs}
  let safe =
    state.torches
    ->Array.map(actor => Evidence.sample(world, Null.make(actor), options, context.query))
    ->torchSafety
  let next = {...state, torches: []}
  if state.trailblaze == 1 {
    let torchSide = footfallsTorchSides->Map.get(safe->Array.join(","))->Null.fromOption
    {state: {...next, torchSide}}
  } else {
    {state: next, alerts: torchAlert(safe)->Option.mapOr([], alert => [alert])}
  }
}

let rules = [
  bindAbility({
    id: "torch-collect",
    eventKind: StartsUsing,
    match: {abilityId: One("7927"), source},
    updateState: rememberTorch,
  }),
  bindPositionCast({
    id: "torch-safety",
    eventKind: StartsUsing,
    match: {abilityId: One("7927"), source},
    delayMs: Fixed(500.0),
    suppressMs: Fixed(1000.0),
    guard: inDoor,
    capture: captureTorches,
    request: requestTorches,
    postRun: warnTorches,
  }),
  bindAbility({
    id: "vent-initial-collect",
    eventKind: StartsUsing,
    match: {abilityId: One("7925")},
    updateState: rememberInitial,
  }),
  bindAbility({
    id: "vent-later-collect",
    eventKind: ActionEffect,
    match: {abilityId: Many(["7923", "7924"])},
    updateState: rememberLater,
  }),
  initialVents,
  laterVents,
  bindPositionCast({
    id: "quadruped-direction",
    eventKind: StartsUsing,
    match: {abilityId: Many(["7A04", "7A05"]), source},
    capture: actorCapture,
    request: requestLatest,
    guard: inDoor,
    postRun: warnQuadruped,
  }),
  bindPositionCast({
    id: "first-clone-position",
    eventKind: StartsUsing,
    match: {abilityId: One("7952")},
    condition: beforeFlare,
    delayMs: Fixed(300.0),
    capture: actorCapture,
    guard: inDoor,
    request: requestAfterDelay,
    postRun: warnFirstClone,
  }),
  bindPositionCast({
    id: "gorgospit-position",
    eventKind: StartsUsing,
    match: {abilityId: One("7932")},
    condition: inGorgospit,
    guard: inDoor,
    capture: actorCapture,
    request: requestLatest,
    postRun: warnGorgospit,
  }),
]
