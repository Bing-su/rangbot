open ZodSchema

type raw = unknown
@tag("kind")
type parsed<'event> =
  | @as("event") Accepted({event: 'event}) | @as("invalid") Malformed({reason?: string})
@val @scope("Object") external withFields: (dict<raw>, 'base, 'extra) => 'combined = "assign"
@val @scope("Object")
external mergeObservation: (LogObservations.candidate, 'fields) => LogObservations.candidate =
  "assign"
@val @scope("Object") external freeze: 'value => 'value = "freeze"
@val external toNumber: string => float = "Number"
@send external clone: t<'value> => t<'value> = "clone"
@send external length: (t<array<'value>>, int) => t<array<'value>> = "length"
@send external safeInteger: t<float> => t<float> = "safe"
@module("zod") @scope("z") external tuple: array<t<string>> => t<(string, string)> = "tuple"

let pair = (left, right) => tuple([left, right])

// Dispatch distinguishes a family that has no handler from one with malformed data.
let normalizeObservation = (schema, candidate: option<raw>): option<parsed<'event>> =>
  candidate->Option.map(candidate =>
    switch safeParse(schema, candidate).data {
    | Some(event) => Accepted({event: freeze(event)})
    | None => Malformed({})
    }
  )

external observation: LogObservations.candidate => raw = "%identity"
let validateCandidate = (candidate, schema) =>
  normalizeObservation(schema, Some(observation(candidate)))
