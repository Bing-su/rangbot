module Driver = EncounterDriver
type hook = {...EncounterCompiler.trigger, request: unit => RuleTask.positionRequest}
external query: hook => EncounterCompiler.trigger = "%identity"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@send external same: (Vitest.matcher, 'value) => unit = "toBe"
@val @scope("Object") external merge: (dict<unit>, 'base, 'patch) => unknown = "assign"
let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let driver = (encounter, id) => Driver.create({encounter: Replay.raw(encounter)}, id, None, None)
let enter = (run: Driver.driver) =>
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0, "zoneId": "123"}))->ignore
let compile = (triggers, catalog) =>
  EncounterCompiler.compileEncounter(
    {id: "driver", zoneId: One("123"), triggers},
    None,
    {en: catalog, ko: ""},
  )
let text = value => dict{"code": Replay.raw("0038"), "text": Replay.raw(value)}

Vitest.verify("selects queries from their originating frame and rejects ambiguous history", () => {
  let registration = compile(
    [
      query({
        id: "query",
        eventKind: "gameLog",
        match: text("query"),
        request: () => {actorIds: ["40000001"], maxAgeMs: 100.0, timeoutMs: 1000.0},
      }),
    ],
    "",
  )
  let run = driver(registration.encounter, "driver")
  enter(run)
  let first = run.log(1.0, "ChatLog 00:0038::query")
  let second = run.log(2.0, "ChatLog 00:0038::query")
  Vitest.expect(() => run.request(None))->throws("issued 2")
  equal(run.request(Some(first)).requestId == run.request(Some(second)).requestId, false)
  equal(Some(run.request(Some(second)).issuedSequence), second.sequence)
})

[
  (Replay.raw({"sequence": 12}), "Unexpected input sequence gap: 10 -> 12"),
  (Replay.raw({"sequence": 9}), "Input sequence is out of order"),
  (Replay.raw({"sourceId": "other"}), "Unexpected input source"),
  (Replay.raw({"elapsedMs": -1}), ""),
]->Array.forEach(((patch, expected)) =>
  Vitest.verify("does not consume rejected input " ++ Driver.json(patch), () => {
    let run = driver({"id": "driver", "zoneId": "123"}, "driver")
    run.next(
      Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0, "zoneId": "123", "sequence": 10}),
    )->ignore
    let previous = run.session
    let invalid = merge(dict{}, {"kind": "tick", "elapsedMs": 1}, patch)
    Vitest.expect(() => run.next(Driver.wire(invalid)))->throws(expected)
    Vitest.expect(run.session)->same(previous)
    equal(run.frames->Array.length, 1)
    equal(run.tick(2.0).sequence, Some(11.0))
  })
)

type timedTrigger = {...EncounterCompiler.trigger, delayMs: float}
external timed: timedTrigger => EncounterCompiler.trigger = "%identity"

Vitest.verify(
  "records logical deadlines separately from receipt time, including imported ticks and reset",
  () => {
    let registration = compile(
      [
        timed({
          id: "delayed",
          eventKind: "gameLog",
          match: text("go"),
          delayMs: 10.0,
          alert: {messageKey: "warning"},
        }),
      ],
      "[messages]\nwarning=\"Warning\"",
    )
    let run = driver(registration.encounter, "driver")
    enter(run)
    run.log(1.0, "ChatLog 00:0038::go")->ignore
    run.next(
      Driver.wire({
        "kind": "log",
        "elapsedMs": 20,
        "imported": true,
        "line": "[12:00:00.000] ChatLog 00:0038::go",
      }),
    )->ignore
    equal(run.frames->Array.at(-1)->Option.map(frame => frame.elapsedMs), Some(20.0))
    partial(run.alerts, [{"messageKey": "warning", "dueMs": 11.0}])
    run.next(Driver.wire({"kind": "reset", "elapsedMs": 21}))->ignore
    run.tick(40.0)->ignore
    equal(run.alerts->Array.length, 1)
    equal(run.session.alerts, [])
    equal(run.failures, [])
    partial(
      at(run.records, 2),
      {
        "sequence": 3.0,
        "receivedAtMs": 20.0,
        "alerts": [{"messageKey": "warning", "dueMs": 11.0}],
      },
    )
    Vitest.expect(() => run.request(None))->throws("Expected one position request at 40ms")
  },
)
