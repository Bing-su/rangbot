module Evidence = PacketEvidence
module Inspect = PacketInspection
module Capture = CaptureDocument
type document = {...Capture.document, @as("format_version") version: int, kind: string}
@val @scope("JSON") external encode: 'input => string = "stringify"
@val @scope("JSON") external pretty: ('input, Null.t<unit>, int) => string = "stringify"
@val @scope("JSON") external parse: string => unknown = "parse"
@val @scope("Reflect") external remove: ('input, string) => bool = "deleteProperty"
@val @scope("Number") external nan: float = "NaN"
@send external toHex: (int, @as(16) _) => string = "toString"
@send external byteValues: Uint8Array.t => Iterator.t<int> = "values"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@send external throwsPattern: (Vitest.matcher, RegExp.t) => unit = "toThrow"
let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let test = Vitest.verify
let build = "2026.10.06.0000.0000"
let byteHex = byte => toHex(byte)->String.padStart(2, "0")
let hex = bytes => bytes->Array.fromIterator->Array.map(byteHex)->Array.join("-")
let bytes = length => Array.fromInitializer(~length, _ => 0)->Uint8Array.fromArray
let dataView = bytes => bytes->TypedArray.buffer->DataView.fromBuffer
let filled = (count, value) => Array.fromInitializer(~length=count, _ => value)->Array.join("-")
let row = (time, opcode, size, ~captured=?, ~payload=?, ()): Capture.wirePacket => {
  let bytes = bytes(32)
  let header = dataView(bytes)
  header->DataView.setUint32(0, 32 + size, ~littleEndian=true)
  header->DataView.setUint16(18, opcode, ~littleEndian=true)
  {
    time,
    opcode,
    size,
    header: bytes->byteValues->hex,
    prefix: payload->Option.getOr(filled(captured->Option.getOr(size), "ab")),
  }
}
let document = (
  packets,
  ~prefixSize=128,
  ~region=OpcodeProfile.Korean,
  ~origin=Capture.Operator,
  ~targetBuild=build,
  ~plugin="3.0.0.0",
  (),
): document => {
  version: 1,
  kind: "packet_capture",
  packets,
  prefixSize,
  source: {region, build: targetBuild, pluginVersion: plugin, regionSource: origin},
}
let capture = packets => document(packets, ())->encode
let packet = (opcode, minimum) => {"opcode": opcode, "minimum_payload_bytes": minimum}
let profile = {"Korean": {"build": build, "packets": {"Countdown": packet(420, 48)}}}
let coverage = (profile, captures) => Evidence.coverage(Replay.raw(profile), captures)
let packetAt = (report: Evidence.coverageReport, group, index) =>
  at(at(report.groups, group).packets, index)
let compare = Evidence.compareCaptures
let baseline = () => capture([row(0.0, 535, 0, ())])

test("finds only pairs recurring across independent actions and absent from baseline", () => {
  let baseline = capture([row(0.0, 535, 0, ()), row(3.0, 420, 64, ())])
  let first = capture([
    row(1.0, 535, 0, ()),
    row(50.0, 420, 48, ()),
    row(51.0, 420, 48, ()),
    row(70.0, 371, 40, ()),
  ])
  let second = capture([row(2.0, 535, 0, ()), row(60000.0, 420, 48, ())])
  let report = compare(baseline, [first, second])
  equal(report.kind, "capture_comparison")
  equal(
    report.packets,
    [{"opcode": 420, "payload_bytes": 48, "action_counts": [2, 1], "first_seen_ms": [50, 60000]}],
  )
  equal(report->encode->parse, report)
})

test("requires two nonempty independent actions with matching source metadata", () => {
  let baseline = baseline()
  let action = capture([row(1.0, 420, 48, ())])
  let packets = [row(2.0, 420, 48, ~captured=48, ~payload=filled(48, "cd"), ())]
  Vitest.expect(() => compare(baseline, [action]))->throws("at least two")
  Vitest.expect(() => compare(capture([]), [action, capture(packets)]))->throws("nonempty")
  Vitest.expect(() =>
    compare(baseline, [action, document(packets, ~region=Chinese, ())->encode])
  )->throws("must match")
})

test("preserves first capture order for interleaved opcodes and lengths", () => {
  let first = capture([row(1.0, 420, 48, ()), row(1.0, 371, 40, ()), row(1.0, 420, 64, ())])
  let second = capture([row(2.0, 420, 64, ()), row(3.0, 371, 40, ()), row(4.0, 420, 48, ())])
  equal(
    compare(baseline(), [first, second]).packets,
    [
      {"opcode": 420, "payload_bytes": 48, "action_counts": [1, 1], "first_seen_ms": [1, 4]},
      {"opcode": 371, "payload_bytes": 40, "action_counts": [1, 1], "first_seen_ms": [1, 3]},
      {"opcode": 420, "payload_bytes": 64, "action_counts": [1, 1], "first_seen_ms": [1, 2]},
    ],
  )
})

[
  (
    "reformatted",
    () =>
      pretty(
        document([row(5.0, 274, 1080, ~captured=128, ())], ()),
        Null.null,
        2,
      )->String.replaceAll("ab-ab", "AB-AB"),
  ),
  ("retimed", () => capture([row(20.0, 274, 1080, ~captured=128, ())])),
  ("longer-prefix", () => document([row(10.0, 274, 1080, ())], ~prefixSize=1080, ())->encode),
]->Array.forEach(((mode, action)) =>
  test("rejects reused evidence: " ++ mode, () => {
    let original = capture([row(5.0, 274, 1080, ~captured=128, ())])
    Vitest.expect(() => compare(baseline(), [original, action()]))->throws("distinct baseline")
  })
)

test("compares full RSVData evidence with different prefix bounds", () => {
  let first = document([row(20.0, 274, 1080, ())], ~prefixSize=1080, ())->encode
  let second =
    document(
      [row(30.0, 274, 1080, ~captured=1080, ~payload=filled(1080, "cd"), ())],
      ~prefixSize=1080,
      (),
    )->encode
  equal(
    compare(baseline(), [first, second]).packets,
    [{"opcode": 274, "payload_bytes": 1080, "action_counts": [1, 1], "first_seen_ms": [20, 30]}],
  )
})

test("accepts equal timestamps and rejects time regressions in coverage", () => {
  coverage(profile, [capture([row(5.0, 420, 48, ()), row(5.0, 420, 48, ())])])->ignore
  Vitest.expect(() =>
    coverage(profile, [capture([row(5.0, 420, 48, ()), row(4.0, 420, 48, ())])])
  )->throws("regresses at packet 2")
})

let invalid = [
  ("version", (sample: document, _) => LogTest.set(sample, "format_version", 2)),
  ("kind", (sample, _) => LogTest.set(sample, "kind", "opcode_inventory")),
  ("unknown", (sample, _) => LogTest.set(sample, "extra", true)),
  ("missing", (sample, _) => remove(sample, "source")),
  ("null", (sample, _) => LogTest.set(sample, "packets", Null.null)),
  ("type", (sample, _) => LogTest.set(sample, "format_version", "1")),
  ("fraction", (_, packet) => LogTest.set(packet, "elapsed_ms", 0.5)),
  ("opcode", (_, packet) => LogTest.set(packet, "opcode", 65536)),
  ("payload", (_, packet) => LogTest.set(packet, "payload_bytes", -1)),
  ("clock", (_, packet) => LogTest.set(packet, "elapsed_ms", 253402300800000.0)),
  ("prefix", (sample, _) => LogTest.set(sample, "payload_prefix_bytes", 42)),
  ("header", (_, packet) => LogTest.set(packet, "header_hex", "00")),
  (
    "count",
    (sample, _) => {
      let packets = Array.fromInitializer(~length=2049, _ => row(1.0, 420, 48, ()))
      LogTest.set(sample, "packets", packets)
    },
  ),
  ("region", (sample, _) => LogTest.set(sample.source, "region", "KR")),
  ("build", (sample, _) => LogTest.set(sample.source, "build", "invalid")),
  ("plugin", (sample, _) => LogTest.set(sample.source, "plugin_version", "invalid")),
  ("provenance", (sample, _) => LogTest.set(sample.source, "region_source", "unknown")),
]
invalid->Array.forEach(((name, mutate)) =>
  test("rejects invalid JSON contract: " ++ name, () => {
    let packet = row(1.0, 420, 48, ())
    let sample = document([packet], ())
    equal(mutate(sample, packet), true)
    Vitest.expect(() => coverage(profile, [encode(sample)]))->throwsPattern(/./u)
  })
)

test("rejects TSV, inconsistent packet headers and incomplete prefixes", () => {
  Vitest.expect(() => coverage(profile, ["# rangbot packet capture v1\n"]))->throwsPattern(/JSON/u)
  let packet = row(0.0, 420, 48, ())
  let inconsistent = document([packet], ())
  equal(LogTest.set(packet, "opcode", 421), true)
  Vitest.expect(() => coverage(profile, [encode(inconsistent)]))->throws(
    "Inconsistent packet header",
  )
  Vitest.expect(() => coverage(profile, [capture([row(0.0, 420, 48, ~captured=47, ())])]))->throws(
    "payload prefix",
  )
})

test("keeps per-region, build and plugin coverage separate", () => {
  let profiles = {
    "Korean": profile["Korean"],
    "Chinese": {"build": build, "packets": {"Countdown": packet(420, 64)}},
  }
  let packets = [row(1.0, 420, 48, ())]
  let report = coverage(
    profiles,
    [
      capture(packets),
      document(packets, ~region=Chinese, ())->encode,
      document(packets, ~plugin="2.9.0.0", ())->encode,
      document(packets, ~targetBuild="2099.01.01.0000.0000", ())->encode,
    ],
  )
  equal(report.groups->Array.length, 4)
  equal(packetAt(report, 0, 0).coverage, {"status": "length_mismatch", "mismatched_bytes": [48]})
  equal(packetAt(report, 1, 0).coverage.status, Evidence.Complete)
  partial(
    at(report.groups, 3),
    {"profile_matched": false, "configured_build": build, "packets": []},
  )
})

test("reports empty, truncated and conflicting coverage without hiding mismatches", () => {
  equal(packetAt(coverage(profile, [capture([])]), 0, 0).coverage.status, Evidence.Unobserved)
  let report = coverage(
    profile,
    [capture([row(0.0, 420, 64, ())]), capture([row(0.0, 420, 48, ()), row(1.0, 420, 16, ())])],
  )
  equal(packetAt(report, 0, 0).coverage, {"status": "complete", "mismatched_bytes": [16]})
  let rsv = {"Korean": {"build": build, "packets": {"RSVData": packet(274, 1080)}}}
  let report = coverage(rsv, [capture([row(0.0, 274, 1080, ~captured=128, ())])])
  equal(packetAt(report, 0, 0).coverage.status, Evidence.Truncated)
})

test("keeps packet-confirmed coverage distinct from inferred or operator evidence", () => {
  let confirmed = document([row(1.0, 420, 64, ())], ~origin=Packet, ())
  let inferred = document([row(2.0, 420, 48, ())], ~origin=Profile, ())
  let group = at(coverage(profile, [encode(confirmed), encode(inferred)]).groups, 0)
  equal(group.regionSources, {"packet": 1, "profile": 1, "operator": 0})
  let packet = at(group.packets, 0)
  let complete = {"status": "complete", "mismatched_bytes": []}
  equal(packet.coverage, complete)
  equal(packet.confirmed, complete)
})

test("rejects duplicate profile opcodes in coverage", () => {
  let ambiguous = {
    "Korean": {"build": build, "packets": {"First": packet(420, 48), "Second": packet(420, 64)}},
  }
  Vitest.expect(() => coverage(ambiguous, [capture([row(0.0, 420, 48, ())])]))->throws(
    "Duplicate opcode",
  )
})

test("projects readable MapEffect fields without requiring an exact total length", () => {
  let sample = capture([
    row(8.0, 422, 8, ()),
    row(
      10.0,
      422,
      16,
      ~captured=16,
      ~payload="78-56-34-12-01-00-03-00-04-FF-FF-FF-FF-FF-FF-FF",
      (),
    ),
    row(12.0, 422, 20, ()),
  ])
  equal(
    Inspect.inspectSingleMapEffect(sample, 422).packets,
    [
      Replay.raw({
        "elapsed_ms": 8,
        "payload_bytes": 8,
        "instance": Null.null,
        "flags": Null.null,
        "location": Null.null,
      }),
      Replay.raw({
        "elapsed_ms": 10,
        "payload_bytes": 16,
        "instance": 0x12345678,
        "flags": 0x30001,
        "location": 4,
      }),
      Replay.raw({
        "elapsed_ms": 12,
        "payload_bytes": 20,
        "instance": 2880154539.0,
        "flags": 2880154539.0,
        "location": 0xab,
      }),
    ],
  )
})

test("shows both ActorCast heading interpretations and nonfinite floats as null", () => {
  let bytes = bytes(32)
  let view = dataView(bytes)
  view->DataView.setUint16(0, 0x1234, ~littleEndian=true)
  view->DataView.setFloat32(16, 1.5, ~littleEndian=true)
  view->DataView.setUint16(24, 28, ~littleEndian=true)
  view->DataView.setUint16(26, 65535, ~littleEndian=true)
  view->DataView.setUint16(28, 32768, ~littleEndian=true)
  let payload = () => bytes->byteValues->hex
  let report = Inspect.inspectActorCast(
    capture([row(9.0, 769, 28, ()), row(10.0, 769, 32, ~captured=32, ~payload=payload(), ())]),
    769,
  )
  equal(at(report.packets, 0).fields, Null.null)
  equal(
    at(report.packets, 1).fields,
    {
      "action": 0x1234,
      "heading_hex": "0000C03F",
      "packed_rad": -3.141593,
      "float_rad": 1.5,
      "x": -999.146,
      "y": 0.015,
      "z": 1000,
    },
  )
  view->DataView.setFloat32(16, nan, ~littleEndian=true)
  let nonfinite = Inspect.inspectActorCast(
    capture([row(0.0, 769, 32, ~captured=32, ~payload=payload(), ())]),
    769,
  )
  equal(
    at(nonfinite.packets, 0).fields->Null.toOption->Option.map(fields => fields.floatRadians),
    Some(Null.null),
  )
})

[Inspect.Eight, Sixteen, TwentyFour, ThirtyTwo]->Array.forEach(slots => {
  let count = Inspect.slotCount(slots)
  test(
    "inspects AoE position window for " ++ Int.toString(count) ++ " slots with explicit truncation",
    () => {
      let offset = 48 + 72 * count
      let payload = filled(offset, "00") ++ "-1C-00-FF-FF-00-80"
      let sample = document(
        [row(10.0, 319, offset + 6, ~captured=offset + 6, ~payload, ())],
        ~prefixSize=2364,
        (),
      )
      let report = Inspect.inspectAbilityExtraAoe(encode(sample), 319, slots)
      equal(report.payloadOffset, offset)
      equal(report.readerMinimum, offset + 6)
      partial(
        at(report.packets, 0),
        {
          "window_hex": "1C00FFFF0080",
          "x_candidate": -999.146,
          "y_candidate": 0.015,
          "z_candidate": 1000,
        },
      )
      let truncated = Inspect.inspectAbilityExtraAoe(
        capture([row(0.0, 319, offset + 12, ~captured=128, ())]),
        319,
        slots,
      )
      equal(at(truncated.packets, 0).window, Null.null)
    },
  )
})
