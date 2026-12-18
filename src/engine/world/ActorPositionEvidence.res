type position = {x: float, y: float, heading?: float}
type observation = {event: position, elapsedMs: float}
type freshness = {maxAgeMs: float}
type result
type read = (string, freshness) => result
@get external kind: result => string = "kind"
@get external observation: result => observation = "observation"

let observed = (read, id, maxAgeMs) => {
  let result = read(id, {maxAgeMs: maxAgeMs})
  kind(result) == "available" ? Some(observation(result)) : None
}

let available = (read, id, maxAgeMs) =>
  observed(read, id, maxAgeMs)->Option.map(sample => sample.event)
