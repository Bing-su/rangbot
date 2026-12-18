open EncounterDefinition
module Evidence = PositionEvidence

type phase = | @as("unknown") Unknown | @as("opening") Opening | @as("later") Later
type star = {actor: Evidence.reference, safe: string}
type state = {phase: phase, stars: dict<star>}
type capture = {actor: Null.t<Evidence.reference>}
type sourceEvent = {sourceId: string}
type starContext = {
  event: sourceEvent,
  world: Evidence.world,
  capture: capture,
  state: state,
  query: option<Evidence.outcome>,
}
type tetherContext = {event: targetEvent, world: Evidence.world, capture: capture, state: state}
type toggleEvent = {id: string}
type interstellarContext = {
  event: toggleEvent,
  world: Evidence.world,
  capture: capture,
  state: state,
  query: option<Evidence.outcome>,
}
type stateContext = {state: state}
type coordinate = option<CompassGeometry.logCoordinate>
type coordinateEvent = {x: coordinate, y: coordinate}
type coordinateContext = {event: coordinateEvent}
type player = {isRole: string => bool, isJob: string => bool}
type world = {player: player}
type playerContext = {world: world}

external bindPositionTether: positionRule<
  tetherEvent,
  tetherMatch,
  'context,
  'state,
  decision<'state>,
  'capture,
> => trigger = "%identity"
external bindPositionToggle: positionRule<
  nameToggle,
  toggleMatch,
  'context,
  'state,
  decision<'state>,
  'capture,
> => trigger = "%identity"

let source = "The Endsinger"
let cast = castFrom(source)
let arena = 100.0
let currentPosition: Evidence.options = {maxAgeMs: 1500.0}
let queryTiming: Evidence.timing = {maxAgeMs: 750.0, timeoutMs: 750.0}

let safeAcrossFromStar = ({x, y}: Evidence.sample) =>
  if y < arena {
    x < arena ? "SE" : "SW"
  } else if x < arena {
    "NE"
  } else {
    "NW"
  }

let interstellarSafePair = ({x, y}: Evidence.sample) =>
  if x == arena {
    y == arena ? None : Some(dict{"first": "E", "second": "W"})
  } else if y == arena {
    Some(dict{"first": "N", "second": "S"})
  } else if x < arena == (y < arena) {
    Some(dict{"first": "NE", "second": "SW"})
  } else {
    Some(dict{"first": "NW", "second": "SE"})
  }

let captureActor = (world: Evidence.world, id): capture => {actor: world.actor(Some(id)).reference}
let requestPosition = (world, capture) =>
  Evidence.missingPositionRequest(world, [capture.actor], currentPosition, queryTiming)

let doomedStars = bindPositionCast({
  id: "doomed-stars",
  eventKind: StartsUsing,
  match: {abilityId: Many(["662E", "6634"]), source: "Doomed Stars"},
  delayMs: Fixed(500.0),
  capture: ({event, world}: starContext) => captureActor(world, event.sourceId),
  request: ({capture, world}: starContext) => requestPosition(world, capture),
  postRun: ({capture, world, state, query}: starContext) => {
    let position = Evidence.sample(world, capture.actor, currentPosition, query)
    switch (capture.actor->Null.toOption, position) {
    | (Some(actor), Some(position)) =>
      let safe = safeAcrossFromStar(position)
      let stars = Dict.copy(state.stars)
      stars->Dict.set(actor.id, {actor, safe})
      {state: {...state, stars}, alerts: [authoredAlert("global.direction." ++ safe)]}
    | _ => {diagnostic: InsufficientEvidence}
    }
  },
})

let fatalismTether = bindPositionTether({
  id: "fatalism-tether",
  eventKind: Tether,
  match: {id: One("00A6"), source},
  capture: ({event, world}: tetherContext) => captureActor(world, event.targetId),
  delayMs: Fixed(10000.0),
  postRun: ({capture, world, state}: tetherContext) => {
    let star =
      capture.actor
      ->Null.toOption
      ->Option.flatMap(actor =>
        if world.actor(Some(actor.id)).matchesReference(capture.actor) {
          state.stars
          ->Dict.get(actor.id)
          ->Option.filter(star => star.actor.generation == actor.generation)
        } else {
          None
        }
      )
    switch star {
    | Some(star) => {alerts: [authoredAlert("global.direction." ++ star.safe)]}
    | None => {diagnostic: InsufficientEvidence}
    }
  },
})

let isOpening = ({state}: interstellarContext) => state.phase == Opening

let interstellar = bindPositionToggle({
  id: "interstellar",
  eventKind: NameToggle,
  match: {toggle: One("00"), name: source},
  condition: isOpening,
  guard: isOpening,
  capture: ({world, event}: interstellarContext) => captureActor(world, event.id),
  delayMs: Fixed(4000.0),
  request: ({capture, world}: interstellarContext) => requestPosition(world, capture),
  postRun: ({capture, world, query}: interstellarContext) => {
    let values =
      Evidence.sample(world, capture.actor, currentPosition, query)->Option.flatMap(
        interstellarSafePair,
      )
    switch values {
    | Some(values) => {
        alerts: [authoredAlert("safePair", ~options={values, speechKey: "safePairSpeech"})],
      }
    | None => {diagnostic: InsufficientEvidence}
    }
  },
})

let eventPosition = (event: coordinateEvent) =>
  switch (CompassGeometry.measured(event.x), CompassGeometry.measured(event.y)) {
  | (Some(x), Some(y)) => Some({CompassGeometry.x, y})
  | _ => None
  }

let later = ({state}: stateContext) => {...state, phase: Later}

let encounter = define({
  id: "ew-trial-endsinger",
  zoneId: Zone("3E5"),
  initialState: () => {phase: Unknown, stars: Dict.make()},
  triggers: [
    doomedStars,
    bindAbility({
      id: "elegeia",
      eventKind: StartsUsing,
      match: {abilityId: Many(["662C", "6682"]), source},
      updateState: ({state}: stateContext) =>
        state.phase == Unknown ? {...state, phase: Opening} : state,
      response: aoe(),
    }),
    fatalismTether,
    cast("galaxias", One("6C69"), knockback()),
    cast("elenchos-middle", One("6644"), callout("global.sides")),
    cast("elenchos-sides", One("6642"), callout("goMiddle")),
    cast("deaths-embrace", One("6649"), spread()),
    onActionEffect(
      "deaths-embrace-feathers",
      {abilityId: One("6649"), source},
      moveAway(),
      ~suppressMs=1000.0,
    ),
    cast("deaths-aporrhoia", One("663D"), callout("avoidLasers", ~options={severity: Info})),
    cast("hubris", One("6652"), tankCleave()),
    bindAbility({
      id: "epigonoi",
      eventKind: StartsUsing,
      match: {abilityId: One("6646"), source},
      condition: ({event}: coordinateContext) =>
        eventPosition(event)->Option.mapOr(false, point => point.x != arena || point.y != arena),
      suppressMs: Fixed(3000.0),
      postRun: ({event}: coordinateContext) => {
        let onCardinal =
          eventPosition(event)->Option.mapOr(false, point => point.x == arena || point.y == arena)
        let message = onCardinal ? "intercardinalEdge" : "cardinalEdge"
        {alerts: [authoredAlert(message, ~options={severity: Info})]}
      },
    }),
    interstellar,
    bindAbility({
      id: "leave-opening",
      eventKind: StartsUsing,
      match: {abilityId: One("6B58"), source},
      updateState: later,
    }),
    bindAbility({
      id: "confirm-later-stage",
      eventKind: ActionEffect,
      match: {abilityId: Many(["6B58", "6B5B"]), source},
      updateState: later,
    }),
    onCast("nemesis", {abilityId: One("664E"), source}, spread(), ~options={condition: isTarget}),
    onCast(
      "ultimate-fate",
      {abilityId: One("6B59"), source},
      callout("tankLimitBreak", ~options={severity: Alarm}),
      ~options={
        condition: ({world}: playerContext) =>
          world.player.isRole("tank") || world.player.isJob("BLU"),
      },
    ),
  ],
})
