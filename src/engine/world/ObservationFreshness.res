@tag("kind")
type result<'sample> =
  | @as("unobserved") Unobserved({observation?: 'sample})
  | @as("available") Available({ageMs: float, observation: 'sample})
  | @as("stale") Stale({ageMs: float, observation: 'sample})

@val @scope("Number") external isSafeInteger: float => bool = "isSafeInteger"
@val @scope("Object") external freeze: 'value => 'value = "freeze"

let observationFreshness = (observation, elapsedMs, maxAgeMs, observedAt) => {
  switch maxAgeMs {
  | Some(maxAgeMs) if !isSafeInteger(maxAgeMs) || maxAgeMs < 0.0 =>
    JsError.RangeError.throwWithMessage(
      "Observation freshness must be a nonnegative integer in milliseconds",
    )
  | _ => ()
  }
  let result = switch observation {
  | None => Unobserved({})
  | Some(observation) =>
    let ageMs = elapsedMs -. observedAt(observation)
    // Evidence is still available at the maximum age.
    switch maxAgeMs {
    | Some(maximum) if ageMs > maximum => Stale({ageMs, observation})
    | _ => Available({ageMs, observation})
    }
  }
  freeze(result)
}
