external table: 'fixture => dict<unknown> = "%identity"
let compare = (current, upstream) => CompareOpcodes.compareOpcodes(table(current), table(upstream))
let equal = LogTest.equal
@send external errorMatches: (Vitest.matcher, RegExp.t) => unit = "toThrow"

Vitest.verify("rejects two local packet layouts with the same regional opcode", () => {
  let build = "2026.10.06.0000.0000"
  let packet = {"opcode": 42, "minimum_payload_bytes": 12}
  let current = {"build": build, "packets": {"ActorMove": packet, "ActorSetPos": packet}}
  let upstream = Dict.fromArray([
    (build, {"ActorMove": {"opcode": 42, "size": 12}, "ActorSetPos": {"opcode": 42, "size": 12}}),
  ])
  Vitest.expect(() => compare({"Chinese": current}, {"Chinese": upstream}))->errorMatches(
    /Duplicate opcode in regional profile/u,
  )
})

Vitest.verify(
  "reports changed builds, opcodes and known sizes without guessing unspecified sizes",
  () => {
    let current = {
      "build": "2026.09.14.0000.0000",
      "packets": {
        "ActorMove": {"opcode": 553, "minimum_payload_bytes": 16},
        "Countdown": {"opcode": 336, "minimum_payload_bytes": 48},
        "NpcYell": {"opcode": 845, "minimum_payload_bytes": 32},
      },
    }
    let next = dict{
      "2026.10.06.0000.0000": {
        "ActorMove": {"opcode": 535, "size": 0},
        "Countdown": {"opcode": 336, "size": 40},
        "MapEffect": {"opcode": 422, "size": 11},
      },
    }
    let report = compare(
      {"Chinese": current, "Global": current, "Korean": current, "TC": current},
      {"Chinese": next, "Global": next, "Korean": next, "TraditionalChinese": next},
    )
    equal(
      report->Array.slice(~start=-5),
      [
        "TC: 2026.09.14.0000.0000 → 2026.10.06.0000.0000",
        "  ActorMove: opcode 553 → 535",
        "  Countdown: decoder minimum 48 B exceeds upstream table 40 B",
        "  NpcYell: missing upstream",
        "  MapEffect: upstream only (opcode 422, table size 11 B)",
      ],
    )
  },
)

Vitest.verify("uses the exact local build when the upstream snapshot lists several builds", () => {
  let packets = {"ActorMove": {"opcode": 535, "minimum_payload_bytes": 16}}
  let current = {"build": "2026.10.06.0000.0000", "packets": packets}
  let next = dict{
    "2026.10.06.0000.0000": {"ActorMove": {"opcode": 535, "size": 16}},
    "2026.11.01.0000.0000": {"ActorMove": {"opcode": 789, "size": 16}},
  }
  let local = {"Chinese": current, "Global": current, "Korean": current, "TC": current}
  let upstream = {"Chinese": next, "Global": next, "Korean": next, "TraditionalChinese": next}
  equal(
    compare(local, upstream),
    [
      "Chinese: 2026.10.06.0000.0000 → 2026.10.06.0000.0000",
      "Global: 2026.10.06.0000.0000 → 2026.10.06.0000.0000",
      "Korean: 2026.10.06.0000.0000 → 2026.10.06.0000.0000",
      "TC: 2026.10.06.0000.0000 → 2026.10.06.0000.0000",
    ],
  )
  let stale = {"build": "2026.09.14.0000.0000", "packets": packets}
  let mixed = {"Chinese": stale, "Global": current, "Korean": current, "TC": current}
  Vitest.expect(() => compare(mixed, upstream))->errorMatches(
    /No unambiguous upstream build for Chinese.*2026\.10\.06.*2026\.11\.01/u,
  )
})
