open EncounterDefinition
open ProtoCarbuncleState
module Compass = CompassGeometry
module Evidence = PositionEvidence
module Position = PositionQueryFields

type snapshot = {x?: Compass.logCoordinate, y?: Compass.logCoordinate}
type action = {...ActionExecutions.fields, targetSnapshot: snapshot}
type observation = {state: state, event: action, world: Evidence.world, nowMs: float}
type rubyRoute = {stones: array<rubyStone>, notBeforeMs: float}
type routeContext = {
  ...observation,
  capture: rubyRoute,
  query?: Position.outcome,
}

external executionFields: action => ActionExecutions.fields = "%identity"
let executionKey = (event: action) => ActionExecutions.actionExecutionKey(executionFields(event))
let quadrants = ["NW", "NE", "SE", "SW"]
let raySpells = ["7703", "7704", "7705", "7706"]
let expectedSafe = [2, 2, 1, 1]
let info = {severity: Info}

let quadrant = (x, y) =>
  if x > 100.0 {
    y < 100.0 ? "NE" : "SE"
  } else if y < 100.0 {
    "NW"
  } else {
    "SW"
  }

let rubyOne = (stones: array<Compass.point>) => {
  let magic = Set.make()
  let poison = Set.make()
  stones->Array.forEach(({x, y}) => {
    // Only magic stones rule out a quadrant. Poison shrinks the safe quadrant to its corner.
    let isPoison = Math.abs(x -. 100.0) < 5.0 && Math.abs(y -. 100.0) < 5.0
    let blocked = isPoison ? poison : magic
    blocked->Set.add(quadrant(x, y))
  })
  switch quadrants->Array.filter(dir => !(magic->Set.has(dir))) {
  | [safe] =>
    let key = poison->Set.has(safe) ? "safeCorner" : "safeQuadrant"
    Some(authoredAlert(key, ~options={...info, values: dict{"dir": safe}}))
  | _ => None
  }
}

let collectingRuby = ({state}: observation) => !state.rubyOneDone

let collectRuby = ({state, event}: observation) => {
  let snapshot = event.targetSnapshot
  switch (Compass.measured(snapshot.x), Compass.measured(snapshot.y)) {
  | (Some(x), Some(y)) => {...state, rubyOneStones: state.rubyOneStones->Array.concat([{x, y}])}
  | _ => state
  }
}

let warnRuby = ({state}: observation): decision<state> => {
  let next = {...state, rubyOneDone: true, rubyOneStones: []}
  switch rubyOne(state.rubyOneStones) {
  | Some(alert) => {state: next, alerts: [alert]}
  | None => {state: next, diagnostic: InsufficientEvidence}
  }
}

let collectStone = ({state, event, world}: observation) => {
  let actor = world.actor(Some(event.sourceId)).reference->Null.toOption
  let wave = raySpells->Array.findIndex(spell => spell == event.abilityId)
  switch actor {
  | Some(actor) if wave >= 0 =>
    let otherStones = state.cluster->Array.filter(stone => stone.actor.id != actor.id)
    {...state, cluster: otherStones->Array.concat([{actor, wave}])}
  | _ => state
  }
}

let newCluster = ({state, event}: routeContext) =>
  state.clusterAction->Null.toOption != Some(executionKey(event))

let markCluster = ({state, event}: routeContext) => {
  ...state,
  clusterAction: Null.make(executionKey(event)),
}

let captureCluster = ({state, nowMs}: routeContext): rubyRoute => {
  stones: state.cluster,
  notBeforeMs: nowMs,
}

let requestCluster = ({capture}: routeContext) =>
  if capture.stones->Array.length == 0 {
    None
  } else {
    Some(
      Position.actors({
        actorIds: capture.stones->Array.map(stone => stone.actor.id),
        notBeforeMs: capture.notBeforeMs,
        maxAgeMs: 500.0,
        timeoutMs: 500.0,
      }),
    )
  }

let waveDirection = (context: routeContext, expectedCount, wave) => {
  let {capture, world} = context
  let blocked = Set.make()
  let evidence: Evidence.options = {maxAgeMs: 500.0, notBeforeMs: capture.notBeforeMs}
  let stones = capture.stones->Array.filter(stone => stone.wave == wave)
  let measured = stones->Array.every(({actor}) =>
    switch Evidence.sample(world, Null.make(actor), evidence, context.query) {
    | None => false
    | Some(position) =>
      blocked->Set.add(quadrant(position.x, position.y))
      true
    }
  )
  let remaining = quadrants->Array.filter(dir => !(blocked->Set.has(dir)))
  if !measured || remaining->Array.length != expectedCount {
    None
  } else {
    switch remaining->Array.find(dir => dir == "SE" || dir == "SW") {
    | Some(south) => Some(south)
    | None => remaining->Array.get(0)
    }
  }
}

let warnCluster = (context: routeContext): decision<state> => {
  let state = {...context.state, cluster: []}
  switch expectedSafe->Array.mapWithIndex((count, wave) => waveDirection(context, count, wave)) {
  | [Some(first), Some(second), Some(third), Some(fourth)] => {
      state,
      alerts: [
        authoredAlert(
          "topazRoute",
          ~options={
            severity: Info,
            durationMs: 12000.0,
            values: dict{"first": first, "second": second, "third": third, "fourth": fourth},
          },
        ),
      ],
    }
  | _ => {state, diagnostic: InsufficientEvidence}
  }
}

let rules = [
  bindAbility({
    id: "ruby-one-collect",
    eventKind: ActionEffect,
    match: {abilityId: One("76FE"), source},
    condition: collectingRuby,
    updateState: collectRuby,
  }),
  bindAbility({
    id: "ruby-one",
    eventKind: ActionEffect,
    match: {abilityId: One("76FE"), source},
    condition: collectingRuby,
    delayMs: Fixed(300.0),
    task: {policy: KeepPending},
    postRun: warnRuby,
  }),
  bindAbility({
    id: "topaz-ray",
    eventKind: StartsUsing,
    match: {abilityId: Many(raySpells), source},
    updateState: collectStone,
  }),
  bindPositionCast({
    id: "topaz-cluster",
    eventKind: ActionEffect,
    match: {abilityId: One("7702"), source},
    condition: newCluster,
    updateState: markCluster,
    capture: captureCluster,
    request: requestCluster,
    postRun: warnCluster,
  }),
]
