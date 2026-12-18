open EncounterDefinition
module Data = ZeromusExtremeState
module Compass = CompassGeometry
module Evidence = PositionEvidence

type capture = {actor: Null.t<Evidence.reference>, wave: int}
type cast = {sourceId: string, x?: Compass.logCoordinate, y?: Compass.logCoordinate}
type context = {
  state: Data.state,
  event: cast,
  world: Evidence.world,
  capture: capture,
  query: option<Evidence.outcome>,
}

let samplePoint = (value: Evidence.sample) => (value :> Compass.point)

let center: Compass.point = {x: 100.0, y: 100.0}
let recent: Evidence.options = {maxAgeMs: 1500.0}
let queryTime: Evidence.timing = {maxAgeMs: 750.0, timeoutMs: 750.0}
let valid = [1, 2, 3, 13, 14, 15]
let intercards = [2, 6, 10, 14]
let cardinalUnsafe = [-1, 0, 1, 4, 5, 11, 12]
let adjacentUnsafe = [-2, 0, 2, 3, 8, 13]

let unsafeDirections = (position: Compass.point) => {
  if Math.round(position.x) == center.x && Math.round(position.y) == center.y {
    intercards
  } else {
    switch Compass.bearingRadians(center, position) {
    | None => []
    | Some(bearing) =>
      let index = Compass.directions16->Array.indexOf(Compass.direction16(bearing))
      let offsets = mod(index, 4) == 0 ? cardinalUnsafe : adjacentUnsafe
      offsets->Array.map(offset => mod(index + offset + 16, 16))
    }
  }
}

let blastWarning = blasts => {
  let unsafe = blasts->Dict.valuesToArray->Array.flatMap(unsafeDirections)->Set.fromArray
  let safe = valid->Array.filter(index => !(unsafe->Set.has(index)))
  let key = switch safe {
  | [index] =>
    Compass.directions16->Array.get(index)->Option.mapOr("avoidLineCleaves", dir => "blast." ++ dir)
  | _ => "avoidLineCleaves"
  }
  authoredAlert(key)
}

let castPosition = ({?x, ?y}: cast): option<Compass.point> =>
  switch (Compass.measured(x), Compass.measured(y)) {
  | (Some(x), Some(y)) => Some({x, y})
  | _ => None
  }

let resolve = ({state, event, capture, world, query}: context): decision<Data.state> => {
  switch capture.actor->Null.toOption {
  | None => {diagnostic: InsufficientEvidence}
  | Some(actor) =>
    let position = switch castPosition(event) {
    | Some(_) as position => position
    | None => Evidence.sample(world, capture.actor, recent, query)->Option.map(samplePoint)
    }
    switch position {
    | None => {diagnostic: InsufficientEvidence}
    | Some(position) if !(state.blasts->Dict.has(actor.id)) =>
      let blasts = Dict.copy(state.blasts)
      blasts->Dict.set(actor.id, position)
      {
        state: {...state, blasts},
        alerts: blasts->Dict.keysToArray->Array.length == 3 ? [blastWarning(blasts)] : [],
      }
    | Some(_) => {}
    }
  }
}

let rule = bindPositionCast({
  id: "miasmic-blasts",
  eventKind: StartsUsing,
  match: {abilityId: One("8B49")},
  delayMs: Fixed(500.0),
  capture: ({state, event, world}: context): capture => {
    actor: world.actor(Some(event.sourceId)).reference,
    wave: state.blastWave,
  },
  guard: ({state, capture}: context) => state.blastWave == capture.wave,
  request: ({capture, event, world}: context) =>
    castPosition(event)->Option.isSome
      ? None
      : Evidence.missingPositionRequest(world, [capture.actor], recent, queryTime),
  postRun: resolve,
})
