module Adapter = InputAdapter
module Router = EncounterRouter
module HostInput = OverlayInput
module Fixture = WireEncounterFixture
type wireEntry = {line?: string, payload?: string}
@module("$project/tests/fixtures/overlay-input.json") external wire: array<unknown> = "default"
@module("$project/tests/fixtures/overlay-events.json") external examples: array<unknown> = "default"
@module("$project/tests/fixtures/status-timeline.kdl?raw")
external statusTimeline: string = "default"
@val @scope("JSON") external encode: 'value => string = "stringify"
@val @scope("Object") external merge: (dict<unit>, 'base, 'patch) => unknown = "assign"
@send external sameReference: (Vitest.matcher, 'value) => unit = "toBe"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@send external throwsPattern: (Vitest.matcher, RegExp.t) => unit = "toThrow"
@get external kind: unknown => string = "type"
@get external zoneId: unknown => option<float> = "zoneID"
@get external party: unknown => array<unknown> = "party"
@get external payload: unknown => string = "payload"
@get external rawLine: OverlayDecoder.event => string = "rawLine"
@get external broadcast: OverlayDecoder.event => unknown = "msg"
@get external values: unknown => array<int> = "values"
external envelope: unknown => wireEntry = "%identity"
let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let sourceId = "overlay-fixture"
let encounter = Replay.raw(Fixture.example)
let initial = () => Adapter.create(encounter, sourceId, None)
let from = (encounter, inputs) => Replay.runOrdered(Replay.raw(encounter), sourceId, inputs, None)
let replay = inputs => from(encounter, inputs)
let verify = (name, run) => Vitest.verify("ordered OverlayPlugin event input " ++ name, run)
let observation = (name, run) => Vitest.verify("shared world observations " ++ name, run)
let message = (value, ~sequence=1.0, ~at=?, ()) =>
  Replay.raw({
    "elapsedMs": at->Option.getOr(sequence),
    "imported": false,
    "kind": "overlayEvent",
    "payload": encode(value),
    "sequence": sequence,
    "sourceId": sourceId,
  })
let control = (kind, sequence, ~at=?, ()) =>
  Replay.raw({
    "elapsedMs": at->Option.getOr(sequence),
    "kind": kind,
    "sequence": sequence,
    "sourceId": sourceId,
  })
let log = (line, sequence, ~at=?, ()) =>
  Replay.raw({
    "elapsedMs": at->Option.getOr(sequence),
    "imported": false,
    "kind": "log",
    "line": line,
    "sequence": sequence,
    "sourceId": sourceId,
  })
let next = (state, input) => Adapter.step(state, input).state
let first = (session: SessionFrame.t) => session.messages->Array.get(0)
let eventKind = (session: SessionFrame.t) =>
  first(session)->Option.map(message => message.event.eventType)
let wireLine = index => at(wire, index)->envelope
let wrapped = line => {"line": line->String.split("|"), "rawLine": line, "type": "LogLine"}
let roster = () => examples->Array.find(entry => kind(entry) == "PartyChanged")->Option.getOrThrow
let mapEvent = {
  "mapID": 0,
  "placeName": "",
  "placeNameSub": "",
  "regionName": "",
  "type": "ChangeMap",
}
let territory = {"type": "ChangeZone", "zoneID": 291, "zoneName": "Area"}

Vitest.verify(
  "reads a party member ID with leading zeros only when it agrees with the numeric objectId",
  () => {
    let roster = roster()
    let member = at(party(roster), 0)
    let raw = id => merge(dict{}, roster, {"party": [merge(dict{}, member, {"id": id})]})->encode
    partial(
      HostInput.read(raw("0010000001"))->Option.map(message => message.event),
      {
        "party": [{"id": "0010000001", "objectId": 268435457}],
      },
    )
    Vitest.expect(() => HostInput.read(raw("0010000002")))->throws(
      "Party member id does not match objectId",
    )
  },
)

examples->Array.forEach(body =>
  verify("preserves " ++ kind(body) ++ " in the same live and replay frame", () => {
    let input = message(body, ())
    let live = Adapter.step(initial(), input)
    let replayed = replay([input])
    equal(live, at(replayed.frames, 0))
    let actual = first(live.state.session)->Option.getOrThrow
    equal(actual.event, body)
    equal(actual.raw, payload(input))
    let expectedZone =
      kind(body) == "ChangeZone" ? zoneId(body)->Option.map(LogTest.Check.hex) : None
    equal(live.state.session.zoneId, expectedZone)
    equal(live.state.session.alerts, [])
  })
)

verify("shares C# serialization, exact IDs and wrapped-cast execution", () => {
  let result = replay(wire)
  let first = first(at(result.frames, 0).state.session)->Option.getOrThrow
  partial(
    first.event,
    {
      "partyInfo": {"partyId": "9223372036854775807", "partyId_2": "-9223372036854775808"},
      "type": "PartyChanged",
    },
  )
  equal(first.raw, wireLine(0).payload->Option.getOrThrow)
  equal(eventKind(at(result.frames, 1).state.session), Some("ChangeZone"))
  equal(
    at(result.frames, 2).state.session.record->Option.map(record => record.kind),
    Some("StartsUsing"),
  )
  equal(eventKind(at(result.frames, 2).state.session), Some("LogLine"))
  partial(result.current.session.alerts, [{"dueMs": 1100.0, "messageKey": "move"}])
  equal(result.current.session.messages->Array.get(0), None)
  equal(result.current.session.record, None)
})

verify("routes a wrapped zone through encounter selection without changing source sequence", () => {
  let rawLine = wireLine(1).line->Option.getOrThrow
  let initial = Router.create([{encounter, id: "example"}], sourceId, None)
  let received = Router.router.step(initial, message(wrapped(rawLine), ())).state
  equal(received.selectedId, Some("example"))
  equal(received.session.sequence, Some(1.0))
  equal(received.session.record->Option.map(record => record.kind), Some("ChangeZone"))
  equal(eventKind(received.session), Some("LogLine"))
})

verify("retains a direct network cast as LogLine and schedules its alert once", () => {
  let expected = HostInput.read(wireLine(2).payload->Option.getOrThrow)->Option.getOrThrow
  equal(expected.event.eventType, "LogLine")
  let direct = log(rawLine(expected.event), 3.0, ~at=100.0, ())
  let result = replay(wire->Array.slice(~end=2)->Array.concat([direct]))
  equal(first(result.current.session)->Option.map(message => message.event), Some(expected.event))
  partial(
    result.current.session.logRuleTasks,
    [{"dueMs": 1100.0, "rule": {"alert": {"messageKey": "move"}}}],
  )
})

verify("feeds wrapped status observations into the same structured timeline executor", () => {
  let definition = {
    "timeline": statusTimeline,
    "timelineTriggers": [{"beforeMs": 0, "entryId": "opening", "messageKey": "openingWarning"}],
    "zoneId": "123",
  }
  let lines = [
    "01|2026-11-03T12:00:00+09:00|123|Example|0123456789abcdef",
    "26|2026-11-03T12:00:00+09:00|D71|Effect|5.00|40000001|Boss|10000001|Player|0A|50000|60000|0123456789abcdef",
  ]
  let tick = control("tick", 3.0, ~at=2500.0, ())
  let logs =
    lines->Array.mapWithIndex((line, index) => log(line, Int.toFloat(index + 1), ~at=0.0, ()))
  let events =
    lines->Array.mapWithIndex((line, index) =>
      message(wrapped(line), ~sequence=Int.toFloat(index + 1), ~at=0.0, ())
    )
  let direct = from(definition, logs->Array.concat([tick]))
  let received = from(definition, events->Array.concat([tick]))
  equal(received.current, direct.current)
  partial(received.current.session.alerts, [{"messageKey": "openingWarning"}])
})

["tick", "reset", "sourceLost"]->Array.forEach(kind =>
  verify("clears frame evidence on " ++ kind, () => {
    let initial = initial()
    let received = next(
      initial,
      message({"inACTCombat": true, "inGameCombat": false, "type": "InCombat"}, ()),
    )
    let after = next(received, control(kind, 2.0, ()))
    equal(first(after.session), None)
    equal(eventKind(received.session), Some("InCombat"))
    equal(first(initial.session), None)
  })
)

verify("skips imports and discards a gapped message before parsing its payload", () => {
  let input = merge(dict{}, message(dict{}, ()), {"payload": "malformed"})
  let imported = Adapter.step(initial(), merge(dict{}, input, {"imported": true}))
  let gap = Adapter.step(imported.state, merge(dict{}, input, {"elapsedMs": 3, "sequence": 3}))
  equal(imported.outcome, Adapter.SkippedImport)
  equal(gap.outcome, Adapter.Discontinuity)
  equal(gap.state.session.sequence, Some(3.0))
  equal(first(gap.state.session), None)
})

verify("never executes ImportedLogLines as live numbered input", () => {
  let result = next(
    initial(),
    message({"logLines": [wireLine(1).line->Option.getOrThrow], "type": "ImportedLogLines"}, ()),
  )
  equal(result.session.zoneId, None)
  equal(result.session.record, None)
  equal(eventKind(result.session), Some("ImportedLogLines"))
})

verify("rejects malformed envelopes and inner logs without changing the prior frame", () => {
  let initial = replay(wire->Array.slice(~end=3)).current
  let zone = wireLine(1).line->Option.getOrThrow
  let invalid = [
    merge(dict{}, message({"inACTCombat": true, "type": "InCombat"}, ()), {"payload": "bad JSON"}),
    message({"inACTCombat": "true", "inGameCombat": false, "type": "InCombat"}, ()),
    message({"line": ["20", "broken"], "rawLine": "20|broken", "type": "LogLine"}, ()),
    message({"line": ["different"], "rawLine": "20|broken", "type": "LogLine"}, ()),
    // Merged slots would join to rawLine. Producers send the original field boundaries.
    message({"line": [zone], "rawLine": zone, "type": "LogLine"}, ()),
    merge(
      dict{},
      message(dict{}, ()),
      {"payload": {"gameVersion": "fixture", "type": "GameVersion"}},
    ),
  ]
  invalid->Array.forEach(input => {
    Vitest.expect(
      () => Adapter.step(initial, merge(dict{}, input, {"elapsedMs": 1100, "sequence": 4})),
    )->throwsPattern(/(Invalid supported (ACT log line|OverlayPlugin event)|Invalid input)/)
  })
  equal(initial.session.sequence, Some(3.0))
  equal(eventKind(initial.session), Some("LogLine"))
  partial(
    initial.session.logRuleTasks,
    [{"dueMs": 1100.0, "rule": {"alert": {"messageKey": "move"}}}],
  )
  equal(initial.session.alerts, [])
})

verify("retains extensions as immutable JSON evidence", () => {
  let snapshot = HostInput.read(
    encode({
      "msg": {"values": [1, 2]},
      "source": "fixture",
      "type": "BroadcastMessage",
    }),
  )->Option.getOrThrow
  equal(snapshot.event.eventType, "BroadcastMessage")
  let msg = broadcast(snapshot.event)
  let nested = values(msg)
  equal(LogTest.frozen(snapshot), true)
  equal(LogTest.frozen(msg), true)
  equal(LogTest.frozen(nested), true)
  equal(LogTest.set(msg, "values", []), false)
})

verify("ignores unknown types while advancing the ordered source clock", () => {
  let result = next(initial(), message({"type": "FutureEvent", "value": 1}, ())).session
  equal(result.sequence, Some(1.0))
  equal(first(result), None)
  equal(result.record, None)
})

observation("keeps numbered membership and the callback roster as independent evidence", () => {
  let roster = roster()
  let entered = next(
    initial(),
    merge(dict{}, at(wire, 1), {"elapsedMs": 1, "sequence": 1, "sourceId": sourceId}),
  )
  let listed = next(entered, log("[12:00:00.000] PartyList 0B:0", 2.0, ()))
  let received = next(listed, message(roster, ~sequence=3.0, ()))
  let queries = WorldState.queries(received.session.world, received.session.elapsedMs, None)
  let unavailable = next(received, control("partyRosterUnavailable", 4.0, ()))
  let afterLoss = WorldState.queries(unavailable.session.world, 4.0, None)
  let recovered = next(unavailable, message(roster, ~sequence=5.0, ()))
  equal(queries.partyMembership(), {"elapsedMs": 2, "members": [], "partyCount": 0, "sequence": 2})
  partial(
    queries.partyRoster(),
    {
      "elapsedMs": 3.0,
      "event": {"party": [{"id": "10000001", "inParty": true}], "type": "PartyChanged"},
      "kind": "overlayEvent",
      "sequence": 3.0,
    },
  )
  equal(afterLoss.partyRoster(), None)
  equal(afterLoss.partyMembership(), queries.partyMembership())
  equal(
    WorldState.queries(recovered.session.world, 5.0, None).partyRoster()->Option.map(roster =>
      roster.sequence
    ),
    Some(5.0),
  )
})

observation(
  "preserves empty party evidence and invalidates player snapshots on replacement",
  () => {
    let player = {"charID": 268435457, "charName": "Player", "type": "ChangePrimaryPlayer"}
    let party = {
      "party": [],
      "partyInfo": {
        "allianceFlags": 0,
        "currentPartyFlags": 0,
        "memberCount": 0,
        "partyId": 0,
        "partyId_2": 0,
        "partyLeaderIndex": 0,
      },
      "type": "PartyChanged",
    }
    let gauge = {
      "Data": {"OathGauge": 0},
      "Job": 19,
      "RawData": [0, 0, 0, 0, 0, 0, 0, 0],
      "type": "JobGaugeChanged",
    }
    let result = replay([
      message(player, ()),
      message(mapEvent, ~sequence=2.0, ()),
      message(party, ~sequence=3.0, ()),
      message(gauge, ~sequence=4.0, ()),
      message(merge(dict{}, player, {"charName": "Renamed"}), ~sequence=5.0, ()),
      message(merge(dict{}, player, {"charID": 268435458}), ~sequence=6.0, ()),
    ])
    let world = index => at(result.frames, index).state.session.world
    let before = world(3)
    let renamed = world(4)
    let replaced = world(5)
    equal(before.party->Option.map(party => party.event.party), Some([]))
    equal(before.gauge->Option.map(gauge => gauge.event), gauge)
    Vitest.expect(renamed)->sameReference(before)
    equal(replaced.party, None)
    equal(replaced.gauge, None)
    Vitest.expect(replaced.map)->sameReference(before.map)
  },
)

observation("retains numbered combat evidence identically through wrapped and direct logs", () => {
  let line = "260|2026-11-03T12:00:00+09:00|0|1|0|1|0123456789abcdef"
  let tick = control("tick", 2.0, ())
  let direct = replay([log(line, 1.0, ()), tick]).current.session
  let received = replay([message(wrapped(line), ()), tick]).current.session
  equal(received.world, direct.world)
  equal(
    direct.world.combat,
    {
      "elapsedMs": 1,
      "event": {"inACTCombat": false, "inGameCombat": true, "type": "InCombat"},
      "kind": "log",
      "sequence": 1,
    },
  )
})

observation(
  "retains facts on pull reset and invalidates them on territory reentry or source loss",
  () => {
    let result = replay([
      message(territory, ()),
      message(mapEvent, ~sequence=2.0, ()),
      control("reset", 3.0, ()),
      message(territory, ~sequence=4.0, ()),
      message(mapEvent, ~sequence=5.0, ()),
      control("sourceLost", 6.0, ()),
    ])
    let world = index => at(result.frames, index).state.session.world
    Vitest.expect(world(2))->sameReference(world(1))
    equal(world(2).map->Option.map(map => map.event), mapEvent)
    equal(world(3), dict{})
    equal(world(4).map->Option.map(map => map.sequence), Some(5.0))
    equal(world(5), dict{})
  },
)

[
  ("[12:00:00.000] Territory 01:123:Area", Replay.raw(territory)),
  ("01|2026-11-03T12:00:00+09:00|123|Area|0", Replay.raw(territory)),
  (
    "[12:00:00.000] ChangeMap 28:578:Region:Place:Sub",
    Replay.raw({
      "mapID": 578,
      "placeName": "Place",
      "placeNameSub": "Sub",
      "regionName": "Region",
      "type": "ChangeMap",
    }),
  ),
  (
    "[12:00:00.000] ChangePrimaryPlayer 02:10000001:Player",
    Replay.raw({
      "charID": 268435457,
      "charName": "Player",
      "type": "ChangePrimaryPlayer",
    }),
  ),
  (
    "[12:00:00.000] 260 104:1:0:1:0",
    Replay.raw({"inACTCombat": true, "inGameCombat": false, "type": "InCombat"}),
  ),
  (
    "260|2026-11-03T12:00:00+09:00|0|1|0|1|0123456789abcdef",
    Replay.raw({
      "inACTCombat": false,
      "inGameCombat": true,
      "type": "InCombat",
    }),
  ),
]->Array.forEach(((line, event)) =>
  Vitest.verify("retains the derived event alongside its ACT record: " ++ line, () => {
    let result = replay([log(line, 1.0, ~at=0.0, ())]).current.session
    equal(result.record->Option.map(record => record.raw), Some(line))
    let logLine = Replay.raw(wrapped(line))
    let expected = if line->String.startsWith("[") {
      [event]
    } else if kind(event) == "InCombat" {
      [logLine, event]
    } else {
      [event, logLine]
    }
    equal(result.messages->Array.map(message => message.event), expected)
    equal(LogTest.frozen(result.messages), true)
    equal(result.sequence, Some(1.0))
  })
)
