module Schema = ZodSchema
type reply = {requestId: string, result: PositionQuery.reply}
let schema: Schema.t<reply> = Schema.strict(PositionQuery.positionQuery.reply)
let request = PositionQuery.request
let equal = LogTest.equal
let accepts = (schema, fixture) => Schema.safeParse(schema, fixture).data->Option.isSome
@val external nan: float = "NaN"

Vitest.verify("requires a measurement time for an empty discovery", () => {
  equal(
    accepts(schema, {"requestId": "discovery", "result": {"kind": "positions", "positions": []}}),
    false,
  )
  equal(
    accepts(
      schema,
      {
        "requestId": "discovery",
        "result": {"kind": "positions", "positions": [], "sampledAtMs": 0.0},
      },
    ),
    true,
  )
})

Vitest.verify(
  "preserves optional evidence requirements without constraining ordinary requests",
  () => {
    let ordinary = {"actorIds": ["40000001"], "maxAgeMs": 1000.0, "timeoutMs": 1000.0}
    equal(Schema.parse(request, ordinary), ordinary)
    let extended = {
      "actorIds": ["40000001"],
      "maxAgeMs": 1000.0,
      "timeoutMs": 1000.0,
      "notBeforeMs": 500.0,
      "required": ["heading", "health", "heading"],
    }
    equal(
      Schema.parse(request, extended),
      {
        "actorIds": ["40000001"],
        "maxAgeMs": 1000.0,
        "timeoutMs": 1000.0,
        "notBeforeMs": 500.0,
        "required": ["heading", "health"],
      },
    )
    equal(
      accepts(
        request,
        {"actorIds": ["40000001"], "maxAgeMs": 1000.0, "timeoutMs": 1000.0, "notBeforeMs": -1.0},
      ),
      false,
    )
    equal(
      accepts(
        request,
        {
          "actorIds": ["40000001"],
          "maxAgeMs": 1000.0,
          "timeoutMs": 1000.0,
          "required": ["unknown"],
        },
      ),
      false,
    )
  },
)

let unavailable = requestId => {"requestId": requestId, "result": {"kind": "unavailable"}}
["query-A_1.2", "2:0:1"]->Array.forEach(requestId =>
  Vitest.verify(`accepts opaque correlation token ${requestId}`, () =>
    equal(Schema.parse(schema, unavailable(requestId)).requestId, requestId)
  )
)

["", "quote\"", "line\n", "pipe|", "x"->String.repeat(129)]->Array.forEach(requestId =>
  Vitest.verify(`rejects unsafe correlation token ${EncounterDriver.json(requestId)}`, () =>
    equal(accepts(schema, unavailable(requestId)), false)
  )
)

let reply = heading =>
  {
    "requestId": "2:0",
    "result": {
      "kind": "positions",
      "positions": [
        {"actorId": "40000001", "x": 1.0, "y": 2.0, "sampledAtMs": 100.0, "heading": heading},
      ],
    },
  }
[
  None,
  Some(0.0),
  Some(-.Math.Constants.pi),
  Some(Math.Constants.pi /. 2.0),
]->Array.forEach(heading =>
  Vitest.verify(
    `accepts optional finite heading ${EncounterDriver.text(heading)} without changing coordinates`,
    () => {
      Schema.parse(schema, reply(heading)).result
      ->Vitest.expect
      ->Vitest.matches({
        "kind": "positions",
        "positions": [{"x": 1.0, "y": 2.0, "heading": heading}],
      })
    },
  )
)

let wire = Replay.raw
[
  wire(Null.null),
  wire("0"),
  wire(nan),
  wire(Float.Constants.positiveInfinity),
  wire(Float.Constants.negativeInfinity),
]->Array.forEach(heading =>
  Vitest.verify(
    `rejects malformed heading ${EncounterDriver.text(heading)} at the input boundary`,
    () => equal(accepts(schema, reply(heading)), false),
  )
)

[
  wire(0.0),
  wire(-1.0),
  wire(1.5),
  wire(4294967296.0),
  wire("17327"),
  wire(Null.null),
]->Array.forEach(bnpcId =>
  Vitest.verify(`rejects invalid NPC selector ${EncounterDriver.text(bnpcId)}`, () =>
    equal(accepts(request, {"bnpcId": bnpcId, "maxAgeMs": 1000.0, "timeoutMs": 1000.0}), false)
  )
)

Vitest.verify("accepts a numeric NPC selector without mixing selection modes", () => {
  let fixture = {"bnpcId": 17327.0, "maxAgeMs": 1000.0, "timeoutMs": 1000.0}
  equal(Schema.parse(request, fixture), fixture)
  equal(
    accepts(
      request,
      {"bnpcId": 17327.0, "maxAgeMs": 1000.0, "timeoutMs": 1000.0, "actorIds": ["40000001"]},
    ),
    false,
  )
})
