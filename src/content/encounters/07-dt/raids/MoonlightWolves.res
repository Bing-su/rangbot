type direction = string
type cleaves = dict<direction>

let direction8: float => direction = CompassGeometry.direction8
let spin8: (direction, float) => direction = CompassGeometry.rotate8
let intercardinals: array<direction> = CompassGeometry.intercardinals
let center: CompassGeometry.point = {x: 100.0, y: 100.0}
let positionMaxAgeMs = 30_000.0

let moonlitShadow = "Moonlit Shadow"

let moonlightPositionRequest = (world: PositionEvidence.world, actorId): option<
  PositionEvidence.request,
> =>
  switch ActorPositionEvidence.available(world.actorPosition, actorId, positionMaxAgeMs) {
  | Some(_) => None
  | None =>
    Some(PositionQueryFields.actors({actorIds: [actorId], maxAgeMs: 1000.0, timeoutMs: 1000.0}))
  }

let moonlightCleave = (
  world: PositionEvidence.world,
  actorId,
  query: option<PositionEvidence.outcome>,
  right,
) => {
  let observed = ActorPositionEvidence.available(world.actorPosition, actorId, positionMaxAgeMs)
  let queried =
    query
    ->PositionQueryFields.positions
    ->Option.flatMap(positions =>
      positions->Array.find(point => world.actor(Some(actorId)).matches(point.actorId))
    )
  let point: option<CompassGeometry.point> = switch queried {
  | Some(point) => Some({x: point.x, y: point.y})
  | None => observed->Option.map(point => {CompassGeometry.x: point.x, y: point.y})
  }
  point
  ->Option.flatMap(CompassGeometry.bearingRadians(center, _))
  ->Option.map(bearing => spin8(direction8(bearing), right ? -2.0 : 2.0))
}

let moonlightQuadrant = (cleaves: cleaves, dash) => {
  let (first, second) = dash == 1 ? ("1", "2") : ("3", "4")
  switch (cleaves->Dict.get(first), cleaves->Dict.get(second)) {
  | (Some(first), Some(second)) =>
    let blocked = Set.fromArray([
      spin8(first, -1.0),
      spin8(first, 1.0),
      spin8(second, -1.0),
      spin8(second, 1.0),
    ])
    switch intercardinals->Array.filter(dir => !(blocked->Set.has(dir))) {
    | [safe] => Some(safe)
    | _ => None
    }
  | _ => None
  }
}
