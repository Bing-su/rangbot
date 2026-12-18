type position = ActorPositions.position
type observation = ActorPositions.sample
type freshness = WorldState.positionQuery
type result = ActorPositions.result
type read = (string, freshness) => result

let observed = (read: read, id, maxAgeMs) =>
  switch read(id, {maxAgeMs: maxAgeMs}) {
  | Available({observation}) => Some(observation)
  | _ => None
  }

let available = (read, id, maxAgeMs) =>
  observed(read, id, maxAgeMs)->Option.map(sample => sample.event)
