open EncounterDefinition
module Geometry = R3sGeometry
module Compass = CompassGeometry
module Position = PositionQueryFields
module Actors = ActorPositionEvidence
module Evidence = PositionEvidence

type state = {tetherId: Null.t<string>, clones: array<Geometry.clone>, resolved: bool}
type event = {
  sourceId: string,
  abilityId: string,
  targetId: string,
  effectId: string,
  x?: Compass.logCoordinate,
  y?: Compass.logCoordinate,
  heading: float,
  durationMs: float,
}
type player = {matches: string => bool}
type world = {...Evidence.world, player: player}
type options = {barbarousBarrageKnockback: string}
type configuration = {options: options}
type context = {state: state, event: event, world: world, context: configuration}
type generation = {generation?: float}
type tether = {...context, capture: generation, query?: Position.outcome}

let emptyTagTeam = () => {tetherId: Null.null, clones: [], resolved: false}
let reset = (_: context) => emptyTagTeam()
let personal = ({event, world}: context) => world.player.matches(event.targetId)
let personalTether = ({event, world}: tether) => world.player.matches(event.targetId)

let freshness = 1000.0
let captureGeneration = ({event, world}: tether): generation => {
  let generation = world.actor(Some(event.sourceId)).generation
  switch generation {
  | Some(generation) => {generation: generation}
  | None => {}
  }
}
let rememberTether = ({state, event, world}: tether) => {
  ...state,
  tetherId: world.actor(Some(event.sourceId)).id->Null.fromOption,
}
let currentTether = ({event, world, capture}: tether) =>
  world.actor(Some(event.sourceId)).generation == capture.generation

let requestTether = ({event, world}: tether) =>
  if Actors.observed(world.actorPosition, event.sourceId, freshness)->Option.isSome {
    None
  } else {
    Some(Position.actors({actorIds: [event.sourceId], maxAgeMs: freshness, timeoutMs: 1000.0}))
  }

let warnTether = (context: tether): decision<state> => {
  let {event, world} = context
  if !currentTether(context) {
    {diagnostic: InsufficientEvidence}
  } else {
    let live = Actors.available(world.actorPosition, event.sourceId, freshness)
    let point = switch Position.positions(context.query) {
    | None => live->Option.map(position => {Compass.x: position.x, y: position.y})
    | Some(positions) =>
      let actor = world.actor(Some(event.sourceId))
      positions
      ->Array.find(sample => actor.matches(sample.actorId))
      ->Option.map(sample => {Compass.x: sample.x, y: sample.y})
    }
    switch point->Option.flatMap(Geometry.pointDirection) {
    | Some(dir) => {
        alerts: [authoredAlert("tethered", ~options={severity: Info, values: dict{"dir": dir}})],
      }
    | None => {diagnostic: InsufficientEvidence}
    }
  }
}

let resolveClones = (state: state, mist): decision<state> => {
  if state.resolved {
    {}
  } else {
    let mine = state.clones->Array.find(clone => Some(clone.id) == state.tetherId->Null.toOption)
    let other = state.clones->Array.find(clone => Some(clone.id) != state.tetherId->Null.toOption)
    let safe = switch (mine, other) {
    | (Some(mine), Some(other)) => Geometry.cloneSafeSpots(mine, other, mist)
    | _ => None
    }
    switch safe {
    | Some(safe) =>
      switch (safe.first->Array.get(0), safe.first->Array.get(1)) {
      | (Some(first), second) =>
        let durationMs = mist->Option.isNone ? 10700.0 : 12700.0
        let last = safe.last
        let alert = switch second {
        | Some(second) =>
          authoredAlert(
            "safeTwo",
            ~options={
              severity: Info,
              durationMs,
              values: dict{"first": first, "last": last, "second": second},
            },
          )
        | None =>
          authoredAlert(
            "safeOne",
            ~options={severity: Info, durationMs, values: dict{"first": first, "last": last}},
          )
        }
        {state: {...state, resolved: true}, alerts: [alert]}
      | _ => {diagnostic: InsufficientEvidence}
      }
    | None => {diagnostic: InsufficientEvidence}
    }
  }
}

type cloneAttack = {rotation: float, waitForMist: bool}
let cloneAttacks = matchAbility([
  ("9B2C", {rotation: 6.0, waitForMist: false}),
  ("9B2E", {rotation: 2.0, waitForMist: false}),
  ("9BD8", {rotation: 6.0, waitForMist: true}),
  ("9BDA", {rotation: 2.0, waitForMist: true}),
])
let rememberClone = ({event, state, world}: context): decision<state> =>
  switch (Geometry.actorDirection(event.x, event.y), world.actor(Some(event.sourceId)).id) {
  | (Some(dir), Some(id)) =>
    let earlier = state.clones->Array.filter(clone => clone.id != id)
    let attack = cloneAttacks.require(event.abilityId)
    let clone: Geometry.clone = {id, cleave: Geometry.rotate8(dir, attack.rotation)}
    let clones = earlier->Array.concat([clone])
    let next = {...state, clones}
    if clones->Array.length != 2 || attack.waitForMist {
      {state: next}
    } else {
      let resolution = resolveClones(next, None)
      {...resolution, state: resolution.state->Option.getOr(next)}
    }
  | _ => {diagnostic: InsufficientEvidence}
  }

let warnMist = ({event, state}: context) =>
  resolveClones(state, Some(Geometry.direction8(Compass.headingBearingRadians(event.heading))))

let rules = [
  bindAbility({
    id: "tag-team-reset",
    eventKind: StartsUsing,
    match: {abilityId: One("93E7"), source: "Brute Bomber"},
    updateState: reset,
  }),
  bindPositionTether({
    id: "tag-team-tether",
    eventKind: Tether,
    match: {id: One("0112")},
    condition: personalTether,
    capture: captureGeneration,
    updateState: rememberTether,
    guard: currentTether,
    request: requestTether,
    task: {key: _ => "tether", cancelOn: {triggerId: One("tag-team-reset")}},
    postRun: warnTether,
  }),
  bindAbility({
    id: "tag-team-clone",
    eventKind: StartsUsing,
    match: {abilityId: Many(cloneAttacks.keys), source: "Brute Distortion"},
    postRun: rememberClone,
  }),
  bindCastExtra({
    id: "tag-team-mist",
    eventKind: StartsUsingExtra,
    match: {id: One("9BD7")},
    delayMs: Fixed(100.0),
    task: {cancelOn: {triggerId: One("tag-team-reset")}},
    postRun: warnMist,
  }),
]
