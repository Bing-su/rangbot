open EncounterDefinition
module Fight = WickedThunderSavageState
module Replicas = WickedThunderSavageReplicas
module Compass = CompassGeometry
module Evidence = PositionEvidence
type state = Fight.state
type context = Fight.context
type moveEvent = {id: string, x: float, y: float, heading: float}
type moveContext = {state: state, event: moveEvent, world: Fight.world}
type resolutionCapture = {phase: int, round: int, dueAtMs: float}
type resolution = Fight.captured<resolutionCapture>
type placedCannon = {direction: string, color: string}
type cannonChoices = {first: string, second: string, selected: option<string>}

type point = {x: float, y: float, heading?: float}

let sunriseTowerAxis = (point: point, ~afterJump=false) => {
  let bearing = Compass.bearingRadians(Replicas.center, {x: point.x, y: point.y})
  switch (bearing, point.heading) {
  | (Some(bearing), Some(heading)) =>
    let location = Replicas.direction8(bearing)
    if !afterJump && !Replicas.isCardinal(location) {
      None
    } else {
      let opposite = Replicas.isCardinal(
        Replicas.direction8(Compass.headingBearingRadians(heading)),
      )
      // The moved clone's landing can be off a cardinal, so round to four sides.
      let northSouth = afterJump
        ? Float.mod(Math.round(bearing /. (Compass.pi /. 2.0)), 2.0) == 0.0
        : location == "N" || location == "S"
      Some(northSouth == opposite ? "NS" : "EW")
    }
  | _ => None
  }
}

let towerDirection = (axis, role, priority) =>
  switch (axis, role, priority) {
  | (None, _, _) => "unknown"
  | (Some(axis), Some("dps"), true) => axis == "NS" ? "N" : "E"
  | (Some(axis), Some("tank" | "healer"), true) => axis == "NS" ? "S" : "W"
  | (Some(axis), _, _) => axis
  }
let cannonBait = (axis, selected, uptime) =>
  switch axis {
  | None => "unknown"
  | Some(axis) =>
    let opposite = axis == "NS" ? "EW" : "NS"
    let baitAxis = uptime ? axis : opposite
    switch selected {
    | None => baitAxis
    | Some(selected) if baitAxis == "NS" => selected == "NE" || selected == "NW" ? "N" : "S"
    | Some(selected) => selected == "NE" || selected == "SE" ? "E" : "W"
    }
  }

let cannonChoices = (cannons: array<placedCannon>, color, role, priority): cannonChoices => {
  let matching =
    cannons->Array.filterMap(cannon => cannon.color == color ? Some(cannon.direction) : None)
  // Role priority needs all four cannons and exactly two matching the chosen color.
  let complete =
    cannons->Array.length == 4 &&
    cannons->Array.map(cannon => cannon.direction)->Set.fromArray->Set.size == 4 &&
    matching->Array.length == 2
  if !complete {
    {first: "unknown", second: "unknown", selected: None}
  } else if priority && role->Option.isSome {
    let order = role == Some("dps") ? ["NE", "SE", "SW"] : ["NW", "SW", "SE"]
    let selected = order->Array.find(direction => matching->Array.includes(direction))
    {first: selected->Option.getOr("unknown"), second: "unknown", selected}
  } else {
    {
      first: matching->Array.get(0)->Option.getOr("unknown"),
      second: matching->Array.get(1)->Option.getOr("unknown"),
      selected: None,
    }
  }
}

let sunriseCallout = (
  sunrise: Fight.sunrise,
  axis,
  cannons,
  options: Fight.options,
  world: Fight.world,
  durationMs,
) =>
  switch sunrise.debuff->Null.toOption {
  | None => None
  | Some(debuff) =>
    let role = world.player.role()
    let priority = options.sunrise == "snakePrio"
    if debuff.long == (sunrise.round == 0) {
      let direction = towerDirection(axis, role, priority)
      Some(
        authoredAlert("sunriseTower", ~options={durationMs, values: dict{"direction": direction}}),
      )
    } else {
      let color = debuff.color == "yellow" ? "blue" : "yellow"
      let {first, second, selected} = cannonChoices(cannons, color, role, priority)
      let bait = cannonBait(axis, selected, options.sunriseUptime)
      let key = selected->Option.isNone && first != "unknown" ? "sunriseCannons" : "sunriseCannon"
      let mode = options.sunriseUptime ? "Uptime" : "Normal"
      Some(
        authoredAlert(
          key,
          ~options={
            durationMs,
            values: dict{
              "color": color,
              "first": first,
              "second": second,
              "bait": bait,
              "mode": mode,
            },
          },
        ),
      )
    }
  }

let inSunrise = (state: state) => state.phase == "sunrise"
let needsDebuff = (context: context) =>
  inSunrise(context.state) &&
  context.state.sunrise.debuff->Null.toOption->Option.isNone &&
  Fight.personal(context)

let rememberDebuff = ({state, event}: context): decision<state> => {
  let color = event.effectId == "FA0" ? "yellow" : "blue"
  let long = event.durationMs > 30000.0
  let debuff: Fight.sunriseDebuff = {color, long}
  let key = "sunriseDebuff" ++ color ++ (long ? "Long" : "Short")
  {
    state: {...state, sunrise: {...state.sunrise, debuff: Null.make(debuff)}},
    alerts: [authoredAlert(key, ~options={severity: Info})],
  }
}

let needsClone = ({state}: context) =>
  inSunrise(state) && state.sunrise.round == 0 && state.sunrise.clone->Null.toOption->Option.isNone

let rememberClone = ({state, event, world}: context) => {
  let actor = world.actor(Some(event.id))
  switch actor.id {
  | Some(id) =>
    let clone: Evidence.reference = {id, generation: actor.generation->Null.fromOption}
    {...state, sunrise: {...state.sunrise, clone: Null.make(clone)}}
  | None => state
  }
}

let cloneMoved = ({state, event, world}: moveContext) =>
  switch state.sunrise.clone->Null.toOption {
  | Some(clone) =>
    inSunrise(state) &&
    state.sunrise.round == 1 &&
    world.actor(Some(clone.id)).matches(event.id) &&
    world.actor(Some(event.id)).generation == clone.generation->Null.toOption
  | None => false
  }

let rememberSecondTowers = ({state, event}: moveContext) => {
  let towerAxis = sunriseTowerAxis(
    {x: event.x, y: event.y, heading: event.heading},
    ~afterJump=true,
  )
  {...state, sunrise: {...state.sunrise, towerAxis: towerAxis->Null.fromOption}}
}

let roundOpen = (state: state, nowMs) =>
  inSunrise(state) &&
  state.sunrise.round < 2 &&
  state.sunrise.resolvedAtMs->Null.toOption->Option.mapOr(true, past => nowMs -. past >= 1000.0)
let collectOpen = ({state, nowMs}: context) => roundOpen(state, nowMs)
let resolveOpen = ({state, nowMs}: resolution) => roundOpen(state, nowMs)

let rememberCannon = ({state, event, world}: context) => {
  let actor = world.actor(Some(event.targetId))
  switch actor.id {
  | Some(id) if !(state.sunrise.cannons->Array.some(cannon => actor.matches(cannon.id))) =>
    let cannon: Fight.cannon = {
      id,
      generation: actor.generation->Null.fromOption,
      color: event.count == "2F4" ? "yellow" : "blue",
    }
    {...state, sunrise: {...state.sunrise, cannons: state.sunrise.cannons->Array.concat([cannon])}}
  | _ => state
  }
}

let captureRound = ({state, nowMs}: resolution): resolutionCapture => {
  phase: state.sabbathSequence,
  round: state.sunrise.round,
  dueAtMs: nowMs +. 200.0,
}
let currentRound = ({state, capture}: resolution) =>
  inSunrise(state) && state.sabbathSequence == capture.phase && state.sunrise.round == capture.round

let cannonRef = (cannon: Fight.cannon): Evidence.reference => {
  id: cannon.id,
  generation: cannon.generation,
}
let requestRound = ({state, world}: resolution) =>
  if state.sunrise.cannons->Array.length != 4 {
    None
  } else {
    let refs = state.sunrise.cannons->Array.map(cannon => Null.make(cannonRef(cannon)))
    let refs = switch state.sunrise.clone->Null.toOption {
    | Some(clone) if state.sunrise.round == 0 => refs->Array.concat([Null.make(clone)])
    | _ => refs
    }
    ReplicaPosition.replicaRequest(refs, Fight.evidenceWorld(world), Some("position"))
  }

let firstAxis = (context: resolution, clone) =>
  ReplicaPosition.replicaPoint(
    clone,
    Fight.evidenceWorld(context.world),
    context.query,
    Some("position"),
  )->Option.flatMap(point => {
    let heading = point.heading
    sunriseTowerAxis({x: point.x, y: point.y, ?heading})
  })

let warnRound = (input: resolution): decision<state> => {
  let {state, world, capture, context, nowMs} = input
  let mechanic = state.sunrise
  let next = {
    ...state,
    sunrise: {
      ...mechanic,
      round: mechanic.round + 1,
      cannons: [],
      towerAxis: Null.null,
      resolvedAtMs: Null.make(nowMs),
    },
  }
  if mechanic.cannons->Array.length != 4 {
    {state: next, diagnostic: InsufficientEvidence}
  } else {
    let axis = switch mechanic.clone->Null.toOption {
    | Some(clone) if mechanic.round == 0 => firstAxis(input, clone)
    | _ => mechanic.towerAxis->Null.toOption
    }
    let cannons = mechanic.cannons->Array.filterMap(cannon => {
      let direction =
        ReplicaPosition.replicaPoint(
          cannonRef(cannon),
          Fight.evidenceWorld(world),
          input.query,
          Some("position"),
        )->Option.flatMap(Replicas.replicaDirection)
      switch direction {
      | Some(direction) if Replicas.intercards->Array.includes(direction) =>
        Some({direction, color: cannon.color})
      | _ => None
      }
    })
    let alerts =
      sunriseCallout(
        mechanic,
        axis,
        cannons,
        context.options,
        world,
        5000.0 -. (nowMs -. capture.dueAtMs),
      )->Option.mapOr([], alert => [alert])
    if (
      axis->Option.isNone ||
      cannons->Array.length != 4 ||
      mechanic.debuff->Null.toOption->Option.isNone
    ) {
      {state: next, alerts, diagnostic: InsufficientEvidence}
    } else {
      {state: next, alerts}
    }
  }
}

let rules = [
  bindEffect({
    id: "sunrise-debuff",
    eventKind: GainsEffect,
    match: {effectId: Many(["FA0", "FA1"])},
    condition: needsDebuff,
    postRun: rememberDebuff,
  }),
  bindExtraControl({
    id: "sunrise-jumping-clone",
    eventKind: ActorControlExtra,
    match: {category: One("003F"), param1: One("1C")},
    condition: needsClone,
    updateState: rememberClone,
  }),
  bindMotion({
    id: "sunrise-second-towers",
    eventKind: ActorMove,
    match: {},
    condition: cloneMoved,
    updateState: rememberSecondTowers,
  }),
  bindCountedEffect({
    id: "sunrise-cannon-collect",
    eventKind: GainsEffect,
    match: {effectId: One("B9A"), count: Many(["2F4", "2F5"])},
    condition: collectOpen,
    updateState: rememberCannon,
  }),
  bindCountedPosition({
    id: "sunrise-resolve",
    eventKind: GainsEffect,
    match: {effectId: One("B9A"), count: Many(["2F4", "2F5"])},
    condition: resolveOpen,
    capture: captureRound,
    delayMs: Fixed(200.0),
    suppressMs: Fixed(1000.0),
    guard: currentRound,
    request: requestRound,
    postRun: warnRound,
  }),
]
