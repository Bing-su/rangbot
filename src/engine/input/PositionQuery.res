open ZodSchema

module Fields = PositionQueryFields
type code = | @as("unavailable") Unavailable | @as("stale") Stale
type unavailable = {kind: code}
type request = {
  ...Fields.timing,
  actorIds?: array<string>,
  bnpcId?: float,
  required?: array<Fields.required>,
  targetName?: string,
}
@tag("kind")
type reply =
  | @as("positions") Positions({positions: array<Fields.sample>, sampledAtMs?: float})
  | @as("distance") Distance({distance: float, sampledAtMs: float})
  | @as("unavailable") UnavailableReply({reason?: string})
type outcome = Fields.outcome
type timing = {maxAgeMs: t<float>, timeoutMs: t<float>, notBeforeMs: t<option<float>>}
type replyFields = {requestId: t<string>, result: t<reply>}
type healthLimits = {current: float, maximum: float}
type search = {positions: array<Fields.sample>, sampledAtMs?: float}
type distance

@val @scope("Object") external assign: (dict<unknown>, timing, 'fields) => 'other = "assign"
external outcome: reply => outcome = "%identity"
external missing: unavailable => outcome = "%identity"

// Queries can search the complete native actor table, including NPCs.
let maximumActors = 629
let milliseconds = finiteNumber()->integral->nonnegativeFloat
let actorId =
  text()->matchText(/^[0-9a-f]{1,8}$/i)->transform(value => HexFields.contentHex(value, 8))
let bnpcId = finiteNumber()->integral->positive->maxFloat(4_294_967_295.0)
let requestId = text()->minText(1)->limitText(128)->matchText(/^[A-Za-z0-9_.:-]+$/)
let timing = {
  maxAgeMs: milliseconds,
  timeoutMs: milliseconds->positive,
  notBeforeMs: milliseconds->optional,
}
let required =
  enumeration([Fields.Heading, Fields.Health])
  ->array
  ->transform(fields => fields->Set.fromArray->Set.values->Array.fromIterator)
  ->readonly
  ->optional
let withTiming = fields => strict(assign(Dict.make(), timing, fields))
let actorIds =
  actorId
  ->array
  ->minItems(1)
  ->maxItems(maximumActors)
  ->refine(ids => ids->Set.fromArray->Set.size == ids->Array.length)
  ->readonly

let request: t<request> = union([
  withTiming({"required": required, "actorIds": actorIds}),
  withTiming({"targetName": text()->minText(1)->limitText(128)}),
  withTiming({"required": required, "bnpcId": bnpcId}),
])
let health: t<healthLimits> = strict({
  "current": milliseconds,
  "maximum": milliseconds->positive,
})
let health = health->refine(value => value.current <= value.maximum)
let sample: t<Fields.sample> = strict({
  "actorId": actorId,
  "bnpcId": bnpcId->optional,
  "heading": finiteNumber()->finite->optional,
  "health": health->optional,
  "sampledAtMs": milliseconds,
  "x": finiteNumber()->finite,
  "y": finiteNumber()->finite,
  "z": finiteNumber()->finite->optional,
})
let search: t<search> = strict({
  "kind": literal("positions"),
  "positions": sample->array->maxItems(maximumActors),
  "sampledAtMs": milliseconds->optional,
})
// An empty search is still an observation of the actor table at a known time.
let search =
  search->refine(reply => reply.positions->Array.length > 0 || reply.sampledAtMs->Option.isSome)
let distance: t<distance> = strict({
  "kind": literal("distance"),
  "distance": finiteNumber()->finite->nonnegativeFloat,
  "sampledAtMs": milliseconds,
})
let reply: t<reply> = discriminated(
  "kind",
  [variant(search), variant(distance), strict({"kind": literal("unavailable")})],
)

type codecs = {reply: replyFields, request: t<request>}
let positionQuery: codecs = {reply: {requestId, result: reply}, request}

let available = (position: Fields.sample, field) =>
  switch field {
  | Fields.Heading => position.heading->Option.isSome
  | Fields.Health => position.health->Option.isSome
  }
let coversRequest = (request: request, samples) => {
  let ids = samples->Array.map((sample: Fields.sample) => sample.actorId)->Set.fromArray
  let exact =
    request.actorIds->Option.mapOr(true, expected =>
      ids->Set.size == expected->Array.length && expected->Array.every(id => ids->Set.has(id))
    )
  let npc =
    request.bnpcId->Option.mapOr(true, expected =>
      samples->Array.every((sample: Fields.sample) => sample.bnpcId == Some(expected))
    )
  let fields =
    request.required->Option.mapOr(true, required =>
      required->Array.every(field => samples->Array.every(available(_, field)))
    )
  request.targetName->Option.isNone &&
  ids->Set.size == samples->Array.length &&
  exact &&
  npc &&
  fields
}
let tooOld = (request: request, nowMs, sampledAtMs) =>
  sampledAtMs > nowMs ||
  sampledAtMs < Option.getOr(request.notBeforeMs, 0.0) ||
  nowMs -. sampledAtMs > request.maxAgeMs

let validatePositionResult = (request, reply, nowMs) =>
  switch reply {
  | Positions({positions, ?sampledAtMs}) =>
    if !coversRequest(request, positions) {
      missing({kind: Unavailable})
    } else {
      let stale = tooOld(request, nowMs, _)
      if (
        sampledAtMs->Option.mapOr(false, stale) ||
          positions->Array.some(position => stale(position.sampledAtMs))
      ) {
        missing({kind: Stale})
      } else {
        outcome(reply)
      }
    }
  | Distance({sampledAtMs}) =>
    if request.targetName->Option.isNone {
      missing({kind: Unavailable})
    } else if tooOld(request, nowMs, sampledAtMs) {
      missing({kind: Stale})
    } else {
      outcome(reply)
    }
  | UnavailableReply(_) => outcome(reply)
  }
