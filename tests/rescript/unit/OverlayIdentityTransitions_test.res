module Router = EncounterRouter
module Adapter = InputAdapter
module Fixture = WireEncounterFixture
@module("$project/tests/fixtures/status-timeline.kdl?raw") external timeline: string = "default"
@val @scope("JSON") external encode: 'value => string = "stringify"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@get external event: SessionInput.message => unknown = "event"
external frame: SessionTimelineCues.frame => TimelineState.frame = "%identity"
type actor = {id: option<string>}
type world = {player: actor}
type target = {targetId: option<string>}
type context = {event: target, world: world}
type player = {
  @as("charID") id: float,
  @as("charName") name: Null.t<string>,
  @as("type") eventType: string,
}
type zone = {@as("zoneID") id: float, zoneName: Null.t<string>, @as("type") eventType: string}

let sourceId = "identity-source"
let time = "2026-11-03T12:00:00+09:00"
let hash = "0123456789abcdef"
let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let verify = (name, run) =>
  Vitest.verify("identity observations from built-in messages " ++ name, run)
let log = (sequence, elapsedMs, line) =>
  Replay.raw({
    "elapsedMs": elapsedMs,
    "imported": false,
    "kind": "log",
    "line": line,
    "sequence": sequence,
    "sourceId": sourceId,
  })
let message = (sequence, elapsedMs, payload, ~imported=false, ()) =>
  Replay.raw({
    "elapsedMs": elapsedMs,
    "imported": imported,
    "kind": "overlayEvent",
    "payload": encode(payload),
    "sequence": sequence,
    "sourceId": sourceId,
  })
let tick = (sequence, elapsedMs) =>
  Replay.raw({
    "elapsedMs": elapsedMs,
    "kind": "tick",
    "sequence": sequence,
    "sourceId": sourceId,
  })
let zone: zone = {id: 291.0, zoneName: Null.make("Example"), eventType: "ChangeZone"}
let player: player = {id: 268435457.0, name: Null.make("Player"), eventType: "ChangePrimaryPlayer"}
let zoneLog = `01|${time}|123|Example|${hash}`
let playerLog = `02|${time}|10000001|Player|${hash}`
let cast = `20|${time}|40000001|Boss|ABCD|Attack|E0000000||1.50|0|0|0|0|${hash}`
let marker = `27|${time}|10000001|Player|0|0|00A9|0|0|0|${hash}`
let beginning = [message(1, 0.0, zone, ()), message(2, 0.0, player, ()), log(3, 100.0, cast)]
let markerEncounter = {
  let condition = ({event, world}: context) =>
    ActorIdentity.sameActor(event.targetId, world.player.id)
  let triggers: array<EncounterCompiler.trigger> = [
    {
      id: "self",
      scope: "encounter",
      eventKind: "headMarker",
      match: dict{"markerId": Replay.raw("00A9")},
      condition: Replay.raw(condition),
      alert: {messageKey: "self"},
    },
    {id: "move", on: {eventId: One("move")}, alert: {messageKey: "move"}},
  ]
  let catalog = "[messages]\nself=\"Self\"\nmove=\"Move\""
  let definition: EncounterCompiler.definition = {
    id: "marker-identity",
    zoneId: One("123"),
    triggers,
  }
  Replay.raw(
    EncounterCompiler.compileEncounter(
      definition,
      Some(`timeline 2 "Marker identity" {
    start "StartsUsing" id="ABCD"
    event "move" 1 name="Move"
}
`),
      {en: catalog, ko: catalog},
    ).encounter,
  )
}
let ordered = (encounter, inputs) =>
  Replay.runOrdered(Replay.raw(encounter), sourceId, inputs, None)
let route = (id, encounter): Router.route => {id, encounter: Replay.raw(encounter)}
let active = () => ordered(Fixture.example, beginning).current

verify("shares log/event identity, self targeting, scheduling and replay behavior", () => {
  let tail = [log(4, 200.0, marker), tick(5, 1100.0)]
  let direct = ordered(
    markerEncounter,
    [log(1, 0.0, zoneLog), log(2, 0.0, playerLog), log(3, 100.0, cast)]->Array.concat(tail),
  )
  let received = ordered(markerEncounter, beginning->Array.concat(tail))
  equal(received.current, direct.current)
  partial(at(received.frames, 3).state.session.alerts, [{"messageKey": "self"}])
  partial(received.current.session.alerts, [{"dueMs": 1100.0, "messageKey": "move"}])
  equal(received.current.session.zoneId, Some("123"))
  equal(received.current.session.playerId, Some("10000001"))
})

verify(
  "selects and changes encounters from numeric zone IDs while preserving the original message",
  () => {
    let initial = Router.router.create(
      [route("one", Fixture.example), route("two", {...Fixture.example, zoneId: "456"})],
      sourceId,
      None,
    )
    let first = Router.router.step(initial, message(1, 0.0, zone, ()))
    let active = Router.router.step(first.state, log(2, 100.0, cast))
    let changed = Router.router.step(active.state, message(3, 200.0, {...zone, id: 1110.0}, ()))
    equal(first.state.selectedId, Some("one"))
    equal(at(first.state.session.messages, 0)->event, zone)
    equal(first.state.session.record, None)
    equal(active.state.session.logRuleTasks->Array.length, 1)
    equal(changed.state.selectedId, Some("two"))
    equal(changed.state.session.logRuleTasks, [])
    equal(changed.state.session.initialZonePending, false)
  },
)

[(0.0, "0"), (3758096384.0, "3758096384"), (268435458.0, "268435458")]->Array.forEach(((
  id,
  label,
)) =>
  verify("cancels pending work on missing or replaced player " ++ label, () => {
    let before = active()
    let after = Adapter.step(before, message(4, 200.0, {...player, id}, ()))
    equal(after.state.session.cleared, true)
    equal(after.state.session.logRuleTasks, [])
    equal(before.session.logRuleTasks->Array.length, 1)
    let expectedId = id == 268435458.0 ? Some("10000002") : None
    equal(after.state.session.playerId, expectedId)
    equal(
      after.state.session.playerName,
      expectedId->Option.flatMap(_ => player.name->Null.toOption),
    )
  })
)

verify(
  "keeps a nullable name unknown and uses eight-digit actor IDs for small numeric values",
  () => {
    let result = ordered(
      markerEncounter,
      [
        message(1, 0.0, {...zone, zoneName: Null.null}, ()),
        message(2, 0.0, {...player, id: 1.0, name: Null.null}, ()),
        log(3, 100.0, marker->String.replace("10000001", "00000001")),
      ],
    )
    equal(result.current.session.playerId, Some("00000001"))
    equal(result.current.session.playerName, None)
    partial(result.current.session.alerts, [{"messageKey": "self"}])
  },
)

verify("cancels scoped structured cues when an event message replaces the player", () => {
  let definition = {
    "timeline": timeline,
    "zoneId": "123",
    "timelineTriggers": [
      {
        "beforeMs": 2000.0,
        "delayMs": 3000.0,
        "entryId": "opening",
        "messageKey": "openingWarning",
      },
    ],
  }
  let active = ordered(
    definition,
    [
      message(1, 0.0, zone, ()),
      message(2, 0.0, player, ()),
      log(
        3,
        0.0,
        `26|${time}|D71|Effect|5.00|40000001|Boss|10000001|Player|00|50000|60000|${hash}`,
      ),
    ],
  ).current
  let changed = Adapter.step(active, message(4, 1000.0, {...player, id: 268435458.0}, ()))
  let ticked = Adapter.step(changed.state, tick(5, 3500.0))
  partial(active.session.pending, [{"dueMs": 3000.0, "messageKey": "openingWarning"}])
  equal(CombatSession.upcoming(active.session, None)->Array.length > 0, true)
  equal(changed.state.session.cleared, true)
  equal(CombatSession.upcoming(changed.state.session, None), [])
  equal(ticked.state.session.alerts, [])
})

verify("retains same-territory reentry invalidation and rejects a stale initial snapshot", () => {
  let active = active()
  let repeated = Adapter.step(active, message(4, 200.0, zone, ()))
  let snapshot = Adapter.step(
    repeated.state,
    Replay.raw({
      "elapsedMs": 200.0,
      "kind": "zoneSnapshot",
      "sequence": 5,
      "sourceId": sourceId,
      "zoneId": "456",
    }),
  )
  let origin = (session: SessionFrame.t) =>
    session.structured
    ->Option.flatMap(structured => frame(structured.frame).clocks->Array.get(0))
    ->Option.map(clock => clock.originMs)
  equal(repeated.state.session.cleared, true)
  equal(repeated.state.session.playerId, None)
  equal(origin(active.session), Some(100.0))
  equal(origin(repeated.state.session), Some(100.0))
  equal(snapshot.state.session.zoneId, Some("123"))
})

verify("does not apply imported or discontinuous identity snapshots", () => {
  let initial = Router.router.create([route("one", Fixture.example)], sourceId, None)
  let skipped = Router.router.step(initial, message(1, 0.0, zone, ~imported=true, ()))
  let lost = Router.router.step(skipped.state, message(3, 100.0, zone, ()))
  let recovered = Router.router.step(lost.state, message(4, 200.0, zone, ()))
  equal(skipped.outcome, Adapter.SkippedImport)
  equal(skipped.state.selectedId, None)
  equal(lost.outcome, Adapter.Discontinuity)
  equal(lost.state.selectedId, None)
  equal(recovered.state.selectedId, Some("one"))
})

verify("does not treat a map ID as a territory or accept a string-valued numeric player ID", () => {
  let active = active()
  let mapped = Adapter.step(
    active,
    message(
      4,
      200.0,
      {
        "mapID": 1110,
        "placeName": "Place",
        "placeNameSub": "Sub",
        "regionName": "Region",
        "type": "ChangeMap",
      },
      (),
    ),
  )
  equal(mapped.state.session.zoneId, Some("123"))
  equal(mapped.state.session.playerId, Some("10000001"))
  Vitest.expect(() =>
    Adapter.step(
      active,
      message(
        4,
        200.0,
        {
          "charID": "10000001",
          "charName": "Player",
          "type": "ChangePrimaryPlayer",
        },
        (),
      ),
    )
  )->throws("Invalid supported OverlayPlugin event:")
  equal(active.session.logRuleTasks->Array.length, 1)
})
