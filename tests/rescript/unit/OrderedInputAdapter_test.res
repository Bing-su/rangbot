module Adapter = InputAdapter
module Fixture = WireEncounterFixture
module Check = LogTest.Check
@module("$project/tests/fixtures/ordered-input.json") external wire: array<unknown> = "default"
@module("$project/tests/fixtures/player-snapshot.json") external player: unknown = "default"
@module("$project/tests/fixtures/position-query-input.json") external distance: unknown = "default"
@module("$project/tests/fixtures/zone-snapshot.json") external initialZone: unknown = "default"
@module("fast-check") external record: 'fields => Check.generator<'value> = "record"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@send external throwsPattern: (Vitest.matcher, RegExp.t) => unit = "toThrow"
@val @scope("Object") external merge: (dict<unit>, 'base, 'patch) => unknown = "assign"
@val @scope("Number") external maximum: float = "MAX_SAFE_INTEGER"
external frame: SessionTimelineCues.frame => TimelineState.frame = "%identity"
let equal = LogTest.equal
let strict = (actual, expected) => Vitest.expect(actual)->LogTest.strictlyEqual(expected)
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let check = (name, run) => Vitest.verify("ordered input adapter " ++ name, run)
let source = "act-1"
let example = Replay.raw(Fixture.example)
let create = (~sourceId=source, ()) => Adapter.create(example, sourceId, None)
let step = Adapter.step
let zone = "01|2026-10-30T12:00:00.1234567+09:00|123|Example|0123456789abcdef"
let cast = "20|2026-10-30T12:00:01.1234567+09:00|40000001|Boss|ABCD|Attack|E0000000||1.50|0|0|0|0|0123456789abcdef"
let log = (sequence, elapsedMs, line, ~imported=false, ()) =>
  Replay.raw({
    "elapsedMs": elapsedMs,
    "imported": imported,
    "kind": "log",
    "line": line,
    "sequence": sequence,
    "sourceId": source,
  })
let snapshot = (sequence, elapsedMs, zoneId) =>
  Replay.raw({
    "elapsedMs": elapsedMs,
    "kind": "zoneSnapshot",
    "sequence": sequence,
    "sourceId": source,
    "zoneId": zoneId,
  })
let signal = (kind, sequence, elapsedMs, ~sourceId=source, ()) =>
  Replay.raw({"elapsedMs": elapsedMs, "kind": kind, "sequence": sequence, "sourceId": sourceId})
let upcoming = state => CombatSession.upcoming(state, Some(3.0))
let origin = (session: SessionFrame.t) =>
  session.structured
  ->Option.flatMap(state => frame(state.frame).clocks->Array.get(0))
  ->Option.map(clock => clock.originMs)

check("accepts the repository player fixture produced by the C# host", () => {
  let session = step(create(), player).state.session
  equal(session.playerId, Some("10000001"))
  equal(session.job, Some(23))
  partial(
    ActorStore.job(WorldState.actors(session.world).records, "10000001"),
    {"observation": {"source": "repository"}},
  )
})
[
  ("playerId 00000000", Replay.raw({"playerId": "00000000"})),
  ("playerId E0000000", Replay.raw({"playerId": "E0000000"})),
  ("playerId invalid", Replay.raw({"playerId": "invalid"})),
  ("job -1", Replay.raw({"job": -1})),
  ("job 256", Replay.raw({"job": 256})),
  ("playerName 1", Replay.raw({"playerName": 1})),
]->Array.forEach(((name, invalid)) =>
  check("rejects invalid repository player data " ++ name, () => {
    Vitest.expect(() => step(create(), merge(dict{}, player, invalid)))->throwsPattern(
      /playerId|playerName|job/,
    )
  })
)
check("accepts a shared distance reply without an unsolicited alert", () => {
  let result = step(create(), distance)
  equal(result.state.session.alerts, [])
  equal(result.state.session.sequence, Some(1.0))
})
check("accepts the same initial-zone wire fixture produced by the C# host", () => {
  equal(step(create(), initialZone).state.session.zoneId, Some("86"))
})
check(
  "preserves the wire territory spelling and normalizes it in both session entry points",
  () => {
    let raw = {"elapsedMs": 0, "kind": "zoneSnapshot", "sequence": 1, "zoneId": "0000ab"}
    let wire = ZodSchema.parse(
      OrderedInputCodec.inputProtocol,
      merge(dict{}, raw, {"sourceId": source}),
    )
    let direct = CombatSession.step(CombatSession.create(example, None), Replay.raw(raw))
    let ordered = step(create(), Replay.raw(wire))
    partial(wire, {"zoneId": "0000ab"})
    partial(ordered.input, {"zoneId": "0000AB"})
    equal(direct.zoneId, Some("AB"))
    equal(ordered.state.session.zoneId, Some("AB"))
  },
)
check("ignores an initial snapshot that arrives after input loss or a zone record", () => {
  let first = step(create(), signal("tick", 1.0, 0.0, ()))
  let gap = step(first.state, signal("tick", 3.0, 1.0, ()))
  let stale = step(gap.state, snapshot(4.0, 2.0, "123"))
  let recovered = step(stale.state, log(5.0, 3.0, zone, ()))
  let obsolete = step(recovered.state, snapshot(6.0, 4.0, "86"))
  equal(stale.state.session.zoneId, None)
  equal(obsolete.state.session.zoneId, Some("123"))
})
check("selects a zone from an ordered snapshot and rejects one after a gap", () => {
  let initial = Adapter.create(Replay.raw({...Fixture.example, zoneId: "000123"}), source, None)
  let entered = step(initial, snapshot(1.0, 0.0, "000123"))
  let active = step(entered.state, log(2.0, 100.0, cast, ()))
  let repeated = step(active.state, log(3.0, 101.0, zone->String.replace("|123|", "|000123|"), ()))
  let gap = step(repeated.state, snapshot(5.0, 102.0, "123"))
  equal(entered.state.session.zoneId, Some("123"))
  equal(origin(active.state.session), Some(100.0))
  equal(origin(repeated.state.session), Some(100.0))
  equal(gap.outcome, Adapter.Discontinuity)
  equal(gap.state.session.zoneId, None)
  Vitest.expect(() => step(entered.state, snapshot(2.0, 1.0, "0")))->throws("Invalid input")
})
check("accepts the same wire fixture used by the C# host checks", () => {
  let first = step(create(), at(wire, 0))
  let second = step(first.state, at(wire, 1))
  let lost = step(second.state, at(wire, 2))
  equal(first.state.session.zoneId, Some("123"))
  equal(lost.state.session.zoneId, None)
  equal(lost.state.session.sequence, Some(3.0))
})
check("does not use an imported zone to select a live encounter", () => {
  let imported = step(create(), log(1.0, 0.0, zone, ~imported=true, ()))
  let live = step(imported.state, log(2.0, 100.0, cast, ()))
  equal(live.state.session.zoneId, None)
  strict(live.state.session.logRuleTasks, [])
})
check("skips imported casts while processing live logs on the same clock", () => {
  let entered = step(create(), log(1.0, 0.0, zone, ()))
  let imported = step(entered.state, log(2.0, 100.0, cast, ~imported=true, ()))
  let live = step(imported.state, log(3.0, 200.0, cast, ()))
  let due = step(live.state, log(4.0, 1200.0, cast, ~imported=true, ()))
  equal(imported.outcome, Adapter.SkippedImport)
  strict(upcoming(imported.state.session), [])
  equal(due.outcome, Adapter.SkippedImport)
  strict(
    due.state.session.alerts,
    [
      {
        "scope": "encounter",
        "dueMs": 1200.0,
        "instruction": Fixture.movement.alert.instruction,
        "messageKey": "move",
      },
    ],
  )
})

type gap = {firstSequence: float, sequenceGap: float, lossMs: float}
check("clears state and discards the first input after a sequence gap", () => {
  let cases: Check.generator<gap> = record({
    "firstSequence": Check.integer({"min": 0.0, "max": 1000000.0}),
    "sequenceGap": Check.integer({"min": 2.0, "max": 64.0}),
    "lossMs": Check.integer({"min": 100.0, "max": 1099.0}),
  })
  Check.verify(
    Check.property(cases, ({firstSequence, sequenceGap, lossMs}) => {
      let entered = step(create(), log(firstSequence, 0.0, zone, ()))
      let synced = step(entered.state, log(firstSequence +. 1.0, 100.0, cast, ()))
      let resumed = firstSequence +. sequenceGap
      let gap = step(synced.state, log(resumed +. 1.0, lossMs, zone, ()))
      let castWithoutZone = step(gap.state, log(resumed +. 2.0, lossMs +. 1000.0, cast, ()))
      let reentered = step(castWithoutZone.state, log(resumed +. 3.0, lossMs +. 1001.0, zone, ()))
      let recovered = step(reentered.state, log(resumed +. 4.0, lossMs +. 1002.0, cast, ()))
      equal(gap.outcome, Adapter.Discontinuity)
      equal(gap.state.session.zoneId, None)
      strict(gap.state.session.logRuleTasks, [])
      strict(castWithoutZone.state.session.alerts, [])
      strict(upcoming(castWithoutZone.state.session), [])
      strict(
        upcoming(recovered.state.session)->Array.get(0),
        Some({"id": "incoming", "remainingMs": 10000.0}),
      )
    }),
    {"numRuns": 100, "examples": [[{firstSequence: 1.0, sequenceGap: 2.0, lossMs: 200.0}]]},
  )
})

check("handles explicit source loss and reset without guessing the zone", () => {
  let entered = step(create(), log(1.0, 0.0, zone, ()))
  let synced = step(entered.state, log(2.0, 100.0, cast, ()))
  let reset = step(synced.state, signal("reset", 3.0, 200.0, ()))
  let lost = step(reset.state, signal("sourceLost", 4.0, 300.0, ()))
  equal(reset.state.session.zoneId, Some("123"))
  strict(reset.state.session.logRuleTasks, [])
  equal(lost.state.session.zoneId, None)
})

check("rejects wrong sources, invalid messages and reordered inputs without changing state", () => {
  let {state} = step(create(), log(1.0, 0.0, zone, ()))
  Vitest.expect(() => step(state, signal("tick", 2.0, 1.0, ~sourceId="act-2", ())))->throwsPattern(
    /source/,
  )
  Vitest.expect(() => step(state, signal("tick", 1.0, 1.0, ())))->throwsPattern(/order/)
  Vitest.expect(() =>
    step(state, merge(dict{}, log(2.0, 1.0, cast, ()), {"imported": "yes"}))
  )->throws("Invalid input: expected boolean, received string")
  equal(state.session.sequence, Some(1.0))
})

Vitest.verify(
  "preserves ordered counters across the signed 32-bit boundary and rejects clock regression",
  () => {
    let signal = (sequence, elapsedMs) => signal("tick", sequence, elapsedMs, ~sourceId="host", ())
    let first = step(create(~sourceId="host", ()), signal(2147483647.0, 2147483647.0))
    let next = step(first.state, signal(2147483648.0, 2147483648.0))
    equal(next.outcome, Adapter.Processed)
    partial(next.state.session, {"sequence": 2147483648.0, "elapsedMs": 2147483648.0})
    Vitest.expect(() => step(next.state, signal(2147483649.0, 2147483647.0)))->throwsPattern(
      /out of order/,
    )
    Vitest.expect(() => step(next.state, signal(2147483650.0, 2147483647.0)))->throwsPattern(
      /out of order/,
    )
  },
)

[
  ("sequence", signal("tick", maximum +. 1.0, 0.0, ~sourceId="host", ())),
  ("elapsedMs", signal("tick", 1.0, maximum +. 1.0, ~sourceId="host", ())),
]->Array.forEach(((field, input)) =>
  Vitest.verify("rejects unsafe " ++ field ++ " before admission", () => {
    Vitest.expect(() => step(create(~sourceId="host", ()), input))->throws(field)
  })
)
