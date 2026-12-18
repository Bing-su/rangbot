module Gauge = JobGauge
module Check = LogTest.Check
type example = {@as("Job") job: int, name: string, fields: dict<Gauge.value>}
@module("$project/tests/fixtures/job-gauges.json") external examples: array<example> = "default"
@val @scope("Object") external merge: (dict<unit>, 'base, 'patch) => unknown = "assign"
@val @scope("JSON") external encode: 'value => string = "stringify"
@val @scope("JSON") external parse: string => unknown = "parse"
@module("fast-check") @variadic
external oneOf: array<Check.generator<'value>> => Check.generator<'value> = "oneof"
@module("fast-check")
external tailCases: (
  Check.generator<GaugeLayouts.definition>,
  Check.generator<array<int>>,
  Check.generator<array<int>>,
  (GaugeLayouts.definition, array<int>, array<int>) => unit,
) => Check.property = "property"
@get external event: SessionInput.message => unknown = "event"
@get external gauge: SessionInput.message => Gauge.result = "gauge"
let equal = LogTest.equal
let equalResult = (actual, expected: Gauge.result) => equal(actual, expected)
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let check = (name, run) => Vitest.verify("current native job-gauge profile " ++ name, run)
let bytes = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
let decode = (job, ~raw=bytes, ()) =>
  Gauge.parse(Replay.raw({"GaugeLayout": Gauge.layout, "Job": job, "RawData": raw}))
let parsed = (result: Gauge.result) =>
  switch result {
  | Decoded({event}) => event
  | _ => JsError.throwWithMessage("Expected a decoded gauge")
  }
let kind = (result: Gauge.result) =>
  switch result {
  | Decoded(_) => "event"
  | Unavailable(_) => "unavailable"
  | Invalid(_) => "invalid"
  }
let parseOverlay = input => OverlayCodecs.parse(Replay.raw(input))
let sourceId = "gauge-test"
let input = (sequence, elapsedMs, capture) =>
  Replay.raw({
    "elapsedMs": elapsedMs,
    "imported": false,
    "kind": "overlayEvent",
    "payload": encode(capture),
    "sequence": sequence,
    "sourceId": sourceId,
  })
let replay = inputs =>
  Replay.runOrdered(Replay.raw(WireEncounterFixture.example), sourceId, inputs, None)
let first = (state: SessionFrame.t) => at(state.messages, 0)

check("covers every declared gauge, including all three newest job declarations", () => {
  equal(Gauge.jobGauge.definitions->Array.length, 22)
  equal(
    examples->Array.map(example => example.job)->Set.fromArray,
    Gauge.jobGauge.definitions->Array.map(definition => definition.job)->Set.fromArray,
  )
})

examples->Array.forEach(({job, name, fields}) =>
  check("reads all " ++ name ++ " fields from independent nonzero little-endian vectors", () => {
    let expected: Gauge.event = {layout: Gauge.layout, job, bytes, fields, name}
    equalResult(decode(job, ()), Gauge.Decoded({event: expected}))
  })
)

check("preserves signed values and source bit fields instead of applying gameplay caps", () => {
  partial(
    decode(25, ~raw=[0, 128, 253, 4, 255, 31, 0, 0], ()),
    {
      "event": {
        "fields": {
          "AstralSoulStacks": 7,
          "AstralStacks": 0,
          "ElementStance": -3,
          "EnochianActive": true,
          "EnochianTimer": -32768,
          "ParadoxActive": true,
          "PolyglotStacks": 255,
          "UmbralStacks": 3,
        },
      },
      "kind": "event",
    },
  )
  partial(
    decode(33, ~raw=[101, 135, 1, 0, 0, 0, 0, 0], ()),
    {
      "event": {
        "fields": {
          "Card1": 5,
          "Card2": 6,
          "Card3": 7,
          "Cards": -30875,
          "CurrentArcana": 8,
          "CurrentDraw": 1,
        },
      },
    },
  )
  partial(
    decode(27, ~raw=[255, 255, 0, 128, 23, 0, 139, 255], ()),
    {
      "event": {
        "fields": {
          "AetherFlags": 255,
          "AttunementCount": 34,
          "AttunementTimer": 32768,
          "AttunementType": 3,
          "SummonTimer": 65535,
        },
      },
    },
  )
})

check("preserves generated Dancer step bytes and uses zero for every out-of-range index", () => {
  let byte = Check.integer({"min": 0.0, "max": 255.0})->Check.map(Float.toInt)
  let steps = Check.array(byte, {"minLength": 4, "maxLength": 4})
  let indices = oneOf([
    Check.integer({"min": 0.0, "max": 3.0}),
    Check.integer({"min": 4.0, "max": 255.0}),
  ])
  Check.verify(
    Check.twoArguments(steps, indices, (steps, index) => {
      let index = Float.toInt(index)
      let current = steps->Array.get(index)->Option.getOr(0)
      let raw = [1, 2]->Array.concat(steps)->Array.concat([index, 0])
      partial(
        decode(38, ~raw, ()),
        {
          "event": {"fields": {"CurrentStep": current, "DanceSteps": steps, "StepIndex": index}},
        },
      )
    }),
    {
      "numRuns": 100,
      "examples": [0.0, 1.0, 2.0, 3.0, 4.0, 255.0]->Array.map(index => ([4, 2, 1, 3], index)),
    },
  )
})

check(
  "preserves generated captures independently of reserved tails and later producer mutation",
  () => {
    let byte = Check.integer({"min": 0.0, "max": 255.0})->Check.map(Float.toInt)
    let length = bytes->Array.length
    Check.verify(
      tailCases(
        Check.constants(Gauge.jobGauge.definitions),
        Check.array(byte, {"minLength": length, "maxLength": length}),
        Check.array(byte, {"maxLength": Gauge.maximumBytes - length}),
        ({job}, prefix, tail) => {
          let input = prefix->Array.concat(tail)
          let before = input->Array.copy
          let known = decode(job, ~raw=prefix, ())->parsed
          let extended = decode(job, ~raw=input, ())->parsed
          // Reserved bytes remain diagnostic evidence. Only the known prefix defines fields.
          equal(extended.fields, known.fields)
          equal(input, before)
          input->Array.setUnsafe(0, -1)
          equal(extended.bytes, before)
        },
      ),
      {"numRuns": 100},
    )
  },
)

check("uses current Ninja, Bard, DarkKnight and Pictomancer spelling/offsets", () => {
  let ninja = decode(30, ())
  let pict = decode(42, ~raw=[50, 0, 5, 63, 48, 0, 0, 0], ())
  partial(ninja, {"event": {"fields": {"Kazematoi": 3, "Ninki": 1}}})
  partial(decode(23, ()), {"event": {"fields": {"RadiantFinaleCoda": 7, "SongFlags": 8}}})
  partial(
    decode(32, ()),
    {"event": {"fields": {"DarkArtsState": 2, "DeliriumStep": 2569, "ShadowTimer": 1541}}},
  )
  partial(
    pict,
    {
      "event": {
        "fields": {
          "LandscapeMotifDrawn": true,
          "MadeenPortraitReady": true,
          "MooglePortraitReady": true,
          "PalleteGauge": 50,
          "WeaponMotifDrawn": true,
        },
      },
    },
  )
  equal((ninja->parsed).fields->Dict.get("HutonTimer"), None)
  equal((pict->parsed).fields->Dict.get("PaletteGauge"), None)
})

[(32, 10), (41, 9), (43, 9)]->Array.forEach(((job, requiredBytes)) =>
  check("reports insufficient capture bytes for job " ++ Int.toString(job), () => {
    equalResult(
      decode(job, ~raw=bytes->Array.slice(~end=8), ()),
      Gauge.Unavailable({reason: Truncated, requiredBytes}),
    )
    equal(decode(job, ~raw=bytes->Array.slice(~end=requiredBytes), ())->kind, "event")
  })
)

check("requires an identified layout and never reinterprets an opaque producer Data object", () => {
  equalResult(
    Gauge.parse(
      Replay.raw({
        "Data": {"HutonTimer": 10000, "Ninki": 75},
        "Job": 30,
        "RawData": bytes->Array.slice(~end=8),
      }),
    ),
    Gauge.Unavailable({reason: UnidentifiedLayout}),
  )
  equalResult(
    Gauge.parse(Replay.raw({"GaugeLayout": "older-layout", "Job": 30, "RawData": bytes})),
    Gauge.Unavailable({reason: UnidentifiedLayout}),
  )
  equalResult(decode(0, ()), Gauge.Unavailable({reason: UnsupportedJob}))
  equalResult(decode(255, ()), Gauge.Unavailable({reason: UnsupportedJob}))
})

[
  Replay.raw(dict{}),
  Replay.raw({"Job": "19", "RawData": bytes}),
  Replay.raw({"Job": 19, "RawData": [256]}),
  Replay.raw({"Job": 19, "RawData": [-1]}),
  Replay.raw({"Job": 19, "RawData": [1.5]}),
  Replay.raw({"Job": 19, "RawData": Array.fromInitializer(~length=73, _ => 0)}),
]->Array.forEach(invalid =>
  check("rejects malformed captures", () => {
    equal(Gauge.parse(merge(dict{}, {"GaugeLayout": Gauge.layout}, invalid))->kind, "invalid")
  })
)

check("freezes exposed capture data and decoded Dancer arrays", () => {
  let capture = decode(38, ~raw=bytes->Array.concat([200]), ())->parsed
  equal(LogTest.set(capture.fields, "Feathers", 255), false)
  equal(LogTest.set(capture.bytes, "0", 255), false)
  equal(LogTest.frozen(capture.fields->Dict.get("DanceSteps")), true)
})

check(
  "feeds an explicit current capture through ordered ingress while preserving Data and null state",
  () => {
    let payload = {
      "Data": Null.null,
      "GaugeLayout": Gauge.layout,
      "Job": 32,
      "RawData": bytes,
      "type": "JobGaugeChanged",
    }
    let result = replay([input(1, 0, payload)])
    let message = first(result.current.session)
    equal(message->gauge, decode(32, ()))
    equal(LogTest.frozen(message->gauge), true)
    partial(message->event, {"Data": Null.null, "RawData": bytes, "type": "JobGaugeChanged"})
    equal(result.current.session.job, None)
    partial(parseOverlay(payload->encode->parse), {"kind": "event"})
    partial(
      parseOverlay({"Data": Null.null, "Job": 32, "RawData": bytes, "type": "JobGaugeChanged"}),
      {"kind": "invalid"},
    )
  },
)

check("retains incomplete or unidentified messages without claiming a usable current gauge", () => {
  let payload = {
    "Data": {"Ninki": 99},
    "Job": 32,
    "RawData": bytes->Array.slice(~end=8),
    "type": "JobGaugeChanged",
  }
  let unidentified = replay([input(1, 0, payload)])
  let truncated = replay([input(1, 0, merge(dict{}, payload, {"GaugeLayout": Gauge.layout}))])
  equalResult(
    first(unidentified.current.session)->gauge,
    Gauge.Unavailable({reason: UnidentifiedLayout}),
  )
  let message = first(truncated.current.session)
  equalResult(message->gauge, Gauge.Unavailable({reason: Truncated, requiredBytes: 10}))
  partial(message->event, payload)
  equal(truncated.current.session.alerts, [])
})

Vitest.verify("retains the latest gauge layout decision after frame evidence clears", () => {
  let payload = {
    "Data": Null.null,
    "Job": 32,
    "RawData": bytes->Array.slice(~end=8),
    "type": "JobGaugeChanged",
  }
  let capture = merge(dict{}, payload, {"GaugeLayout": Gauge.layout, "RawData": bytes})
  let {frames, current} = replay([
    input(1, 0, capture),
    input(2, 1, payload),
    Replay.raw({"elapsedMs": 10, "kind": "tick", "sequence": 3, "sourceId": sourceId}),
    Replay.raw({
      "elapsedMs": 11,
      "kind": "jobGaugeUnavailable",
      "sequence": 4,
      "sourceId": sourceId,
    }),
    input(5, 12, capture),
  ])
  let first = at(frames, 0).state.session
  let tick = at(frames, 2).state.session
  equal(first.world.gauge->Option.flatMap(observation => observation.decoded), Some(decode(32, ())))
  equal(tick.messages, [])
  partial(
    tick.world.gauge,
    {
      "decoded": {"kind": "unavailable", "reason": "unidentified-layout"},
      "elapsedMs": 1,
      "event": payload,
      "sequence": 2,
    },
  )
  equal(at(frames, 3).state.session.world.gauge, None)
  let query = WorldState.queries(current.session.world, 12.0, None)
  equal(query.jobGauge()->Option.flatMap(observation => observation.decoded), Some(decode(32, ())))
})
