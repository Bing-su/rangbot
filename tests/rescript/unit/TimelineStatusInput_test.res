open TimelineScenario
@module("$project/tests/fixtures/status-timeline.kdl?raw") external timeline: string = "default"

type statusEvent = {count: string, effectId: string}
type context = {event: statusEvent}
let binding = {
  "beforeMs": 0,
  "entryId": "opening",
  "messageKey": "openingWarning",
}
let encounter = EncounterCompiler.unknown({
  "timeline": timeline,
  "timelineTriggers": [binding],
  "zoneId": "123",
})
let sourceId = "status-test"
let record = (sequence, elapsedMs, line) =>
  Replay.raw({
    "elapsedMs": elapsedMs,
    "imported": false,
    "kind": "log",
    "line": line,
    "sequence": sequence,
    "sourceId": sourceId,
  })
let zone = record(1, 0, "[12:00:00.000] Territory 01:123:Fixture")
let tick = sequence =>
  Replay.raw({"elapsedMs": 2500, "kind": "tick", "sequence": sequence, "sourceId": sourceId})
let run = (encounter, inputs) => Replay.runOrdered(encounter, sourceId, inputs, None)
let upcoming = (frame: SessionFrame.t) => CombatSession.upcoming(frame, None)

Vitest.verify(
  "declares status fields without claiming snapshots or numeric duration predicates",
  () => {
    equal(TimelineInput.inspect(read(timeline)).diagnostics, [])
    let unsupported = read(`timeline 2 "Input" { start "GainsEffect" durationMs="5000"; event "event" 0 name="Event"; }`)
    let diagnostics = TimelineInput.inspect(unsupported).diagnostics
    equal(
      diagnostics->Array.some(item =>
        item.field == Some("durationMs") &&
        item.kind == "GainsEffect" &&
        item.reason == TimelineSubscription.UnsupportedField
      ),
      true,
    )
  },
)
[
  "[12:00:00.000] StatusAdd 1A:d71:Effect:5.00:40000001:Boss:10000001:Player:0a:50000:60000",
  "26|2026-11-03T12:00:00+09:00|d71|Effect|5.00|40000001|Boss|10000001|Player|0a|50000|60000|0123456789abcdef",
]->Array.forEach(line =>
  Vitest.verify(
    "starts a structured timeline and delivers its alert from either log form: " ++ line,
    () => {
      let begun = run(encounter, [zone, record(2, 0, line)])
      let delivered = run(encounter, [zone, record(2, 0, line), tick(3)])
      partial(upcoming(begun.current.session), [{"id": "opening"}])
      partial(delivered.current.session.alerts, [{"messageKey": "openingWarning"}])
    },
  )
)
[
  "[12:00:00.000] StatusAdd 1A:0D71:Effect:5.00:40000001:Boss:10000001:Player:02:50000:60000",
  "26|2026-11-03T12:00:00+09:00|D71|Effect|5.00|40000001|Boss|10000001|Player|2|50000|60000|0123456789abcdef",
]->Array.forEach(line =>
  Vitest.verify(
    "shares status value comparisons between timeline and trigger hooks: " ++ line,
    () => {
      let encounter = EncounterCompiler.unknown({
        "zoneId": "123",
        "timelineTriggers": [binding],
        "timeline": `timeline 2 "Status" { start GainsEffect effectId="D71" count="2"; event "opening" 2 name="Attack"; }`,
        "encounterLogRules": [
          {
            "id": "status",
            "scope": "encounter",
            "on": {"eventKind": "GainsEffect", "match": {"effectId": "0d71", "count": ["02", "3"]}},
            "condition": ({event}: context) => event.count == "2" && event.effectId == "D71",
            "alert": {"messageKey": "statusWarning"},
          },
        ],
      })
      let result = run(encounter, [zone, record(2, 0, line), tick(3)])
      let observed = result.frames->Array.get(1)->Option.getOrThrow
      partial(observed.state.session.alerts, [{"messageKey": "statusWarning"}])
      partial(result.current.session.alerts, [{"messageKey": "openingWarning"}])
    },
  )
)
Vitest.verify(
  "cancels predictions on removal without inferring the rest of the target's effects",
  () => {
    let result = run(
      encounter,
      [
        zone,
        record(
          2,
          0,
          "[12:00:00.000] StatusAdd 1A:D71:Effect:5.00:40000001:Boss:10000001:Player:00:50000:60000",
        ),
        record(
          3,
          1000,
          "[12:00:01.000] StatusRemove 1E:D71:Effect:opaque:40000001:Boss:10000001:Player:00",
        ),
        tick(4),
      ],
    )
    equal(result.current.session.alerts, [])
    equal(upcoming(result.current.session), [])
  },
)
