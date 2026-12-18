module Evidence = PositionEvidence
module World = WorldState
module Fields = PositionQueryFields
let equal = LogTest.equal
let matches = (actual, expected) => actual->Vitest.expect->Vitest.matches(expected)
external asView: World.queries => Evidence.world = "%identity"
external asTarget: string => Evidence.target = "%identity"
external outcome: {"kind": string, "positions": array<Fields.sample>} => Fields.outcome =
  "%identity"
@val @scope("Object") external setPrototype: ('value, Null.t<unit>) => 'value = "setPrototypeOf"

let id = "400000AB"
let log = body => LogTest.parse("[12:00:00.000] " ++ body)->LogInput.observation->Option.getOrThrow
let position = log(`271 10F:${id}:0:00:00:100:145:0`)
let observed = World.observeActor(World.empty, position, {elapsedMs: 100.0, sequence: 1.0})
let at = now => World.queries(observed, now, None)
let world = at(200.0)
let view = asView(world)
let reply = (sampledAtMs, ~heading=?, ()) => Some(
  outcome({
    "kind": "positions",
    "positions": [
      {
        Fields.actorId: id->String.toLowerCase,
        x: 120.0,
        y: 165.0,
        sampledAtMs,
        ?heading,
      },
    ],
  }),
)
let named = Some(Evidence.Id(id))
let options: Evidence.options = {maxAgeMs: 1000.0}
let headingRequired = {...options, required: "heading"}
let target = (generation): Evidence.reference => {id, generation}
let expired = target(Null.make(999.0))
let local = view.actor(Some(id)).reference
let sample = (view, actor, criteria, result) =>
  Evidence.inspect(view, actor, criteria, result)->Evidence.available
let rejection = (reason): Evidence.result => Evidence.Missing({reason: reason})

Vitest.verify("guarantees heading only for successful heading-required evidence", () => {
  let required = sample(view, named, headingRequired, None)->Option.getOrThrow
  equal(required.heading, Some(0.0))
  let position =
    Evidence.positionEvidence(view, asTarget(id), headingRequired, None)->Option.getOrThrow
  equal(position.heading, Some(0.0))
  let optional = sample(view, named, options, None)->Option.getOrThrow
  equal(optional.heading, Some(0.0))
})

Vitest.verify(
  "uses the same position criteria with each callback's world and a separate reply budget",
  () => {
    let position = Evidence.positionLookup({maxAgeMs: 200.0, required: "heading"}).withQuery({
      maxAgeMs: 50.0,
      timeoutMs: 80.0,
    })
    let later = asView(at(301.0))
    equal(position.request(view, local), None)
    equal(
      position.request(later, local),
      {
        "actorIds": [id],
        "maxAgeMs": 50,
        "timeoutMs": 80,
        "required": ["heading"],
      },
    )
    let observed = position.sample(later, local, reply(300.0, ~heading=1.0, ()))
    matches(observed, {"x": 120, "y": 165, "sampledAtMs": 300, "heading": 1})
    equal(position.sample(later, local, reply(300.0, ())), None)
    equal(position.sample(later, Null.make(expired), reply(300.0, ~heading=1.0, ())), None)
  },
)

["", ":Heading:invalid", ":Heading:0:Heading:1"]->Array.forEach(heading => {
  Vitest.verify(`preserves coordinates without borrowing an older heading: ${heading}`, () => {
    let event = log(`261 105:Change:${id}:PosX:120:PosY:165:PosZ:0${heading}`)
    let next = World.observeActor(observed, event, {elapsedMs: 150.0, sequence: 2.0})
    let current = World.queries(next, 200.0, None)->asView
    matches(
      sample(current, named, options, None),
      {
        "x": 120,
        "y": 165,
        "heading": None,
        "sampledAtMs": 150,
      },
    )
    equal(Evidence.inspect(current, named, headingRequired, None), rejection(Heading))
    let timing: Evidence.timing = {maxAgeMs: 500.0, timeoutMs: 1000.0}
    let actors = [current.actor(Some(id)).reference]
    equal(Evidence.missingPositionRequest(current, actors, options, timing), None)
    equal(
      Evidence.missingPositionRequest(current, actors, headingRequired, timing),
      {
        "actorIds": [id],
        "maxAgeMs": 500,
        "timeoutMs": 1000,
        "required": ["heading"],
      },
    )
  })
})

Vitest.verify(
  "explains rejected evidence without accepting coordinates from another actor lifetime",
  () => {
    equal(Evidence.inspect(view, None, options, None), rejection(InvalidActor))
    equal(Evidence.inspect(view, Some(Reference(expired)), options, None), rejection(ActorChanged))
    equal(Evidence.inspect(view, named, {maxAgeMs: 99.0}, None), rejection(Stale))
    let bounded = World.queries(observed, 200.0, Some(2.0))->asView
    equal(Evidence.inspect(bounded, named, options, None), rejection(Invalidated))
    equal(
      Evidence.inspect(view, named, {...options, notBeforeMs: 101.0}, None),
      rejection(BeforeWindow),
    )
    let empty = World.queries(World.empty, 200.0, None)->asView
    equal(Evidence.inspect(empty, named, options, None), rejection(Unobserved))
    equal(Evidence.inspect(empty, named, headingRequired, reply(150.0, ())), rejection(Heading))
  },
)

Vitest.verify("resolves actor references by ID and generation even without a prototype", () => {
  let reference = setPrototype(target(Null.null), Null.null)
  matches(
    Evidence.inspect(view, Some(Reference(reference)), options, None),
    {
      "kind": "available",
      "sample": {"x": 100, "y": 145, "sampledAtMs": 100},
    },
  )
  let expired = setPrototype(target(Null.make(999.0)), Null.null)
  equal(Evidence.inspect(view, Some(Reference(expired)), options, None), rejection(ActorChanged))
})

Vitest.verify("requests only missing evidence with a separate query age budget", () => {
  let timing: Evidence.timing = {maxAgeMs: 500.0, timeoutMs: 1000.0}
  let criteria = {...headingRequired, notBeforeMs: 101.0}
  let request = (actors, options) => Evidence.missingPositionRequest(view, actors, options, timing)
  let expected = {
    "actorIds": [id],
    "maxAgeMs": 500,
    "timeoutMs": 1000,
    "notBeforeMs": 101,
    "required": ["heading"],
  }
  equal(request([local], options), None)
  equal(request([local], criteria), expected)
  let generation = local->Null.toOption->Option.mapOr(Null.null, actor => actor.generation)
  let duplicate: Evidence.reference = {id: id->String.toLowerCase, generation}
  equal(request([local, Null.make(duplicate)], criteria), expected)
  equal(request([Null.make(expired)], criteria), None)
  equal(request([Null.null], criteria), None)
})

[(99.0, 100, 145, 0, 100), (100.0, 100, 145, 0, 100), (150.0, 120, 165, 1, 150)]->Array.forEach(((
  sampledAtMs,
  x,
  y,
  heading,
  selectedAt,
)) => {
  Vitest.verify(
    "selects a whole sample for reply at " ++ Float.toString(sampledAtMs) ++ " ms",
    () => {
      matches(
        sample(view, named, options, reply(sampledAtMs, ~heading=1.0, ())),
        {
          "x": x,
          "y": y,
          "heading": heading,
          "sampledAtMs": selectedAt,
        },
      )
    },
  )
})

Vitest.verify("does not join a newer position-only reply to an older heading", () => {
  let partial = reply(150.0, ())
  matches(
    sample(view, named, options, partial),
    {"x": 120, "y": 165, "heading": None, "sampledAtMs": 150},
  )
  matches(
    sample(view, named, headingRequired, partial),
    {"x": 100, "y": 145, "heading": 0, "sampledAtMs": 100},
  )
  let empty = World.queries(World.empty, 200.0, None)->asView
  equal(sample(empty, named, headingRequired, partial), None)
})

[
  (100.0, 99.0, Some(100.0)),
  (101.0, 150.0, Some(150.0)),
  (150.0, 150.0, Some(150.0)),
  (151.0, 150.0, None),
]->Array.forEach(((notBeforeMs, replyAt, expectedAt)) => {
  Vitest.verify("requires evidence at or after " ++ Float.toString(notBeforeMs) ++ " ms", () => {
    let selected = sample(view, named, {...options, notBeforeMs}, reply(replyAt, ~heading=1.0, ()))
    equal(selected->Option.map(sample => sample.sampledAtMs), expectedAt)
  })
})

Vitest.verify("keeps observation age separate from the already validated query budget", () => {
  let expired = asView(at(1101.0))
  equal(sample(expired, named, options, None), None)
  matches(
    sample(expired, named, options, reply(1100.0, ~heading=1.0, ())),
    {"x": 120, "sampledAtMs": 1100},
  )
})

Vitest.verify("rejects changed actor generations even with a usable reply", () => {
  let generation = world.actor(Some(id)).generation->Option.getOr(0.0)
  let changed = target(Null.make(generation +. 1.0))
  let queried = reply(150.0, ~heading=1.0, ())
  equal(sample(view, Some(Reference(changed)), options, queried), None)
  equal(sample(view, None, options, queried), None)
})
