module Diagnostics = DiagnosticRecord
module Frame = SessionFrame
module Check = LogTest.Check

let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let check = (title, run) => Vitest.verify("diagnostics " ++ title, run)
let frame = () => CombatSession.create(Replay.raw({"id": "diagnostic", "zoneId": "123"}), None)
let failure: Frame.contentFailure = {hook: "logRule", messageKey: "warning", reason: "exception"}
let append = (entries, kind, time) => Diagnostics.append(entries, kind, time, None)
let execution = (entries, frame, time) =>
  Diagnostics.appendExecution(entries, frame, time, Some(true))
@send external same: (Vitest.matcher, 'expected) => unit = "toBe"
@val @scope("Object") external freeze: 'value => 'value = "freeze"

check("records decisions only when enabled and retains errors while disabled", () => {
  let frame = {...frame(), cleared: true}
  let empty = []
  Vitest.expect(Diagnostics.appendExecution(empty, frame, 0.0, None))->same(empty)
  let entries = execution(empty, frame, 1.0)
  equal(entries->Array.length, 1)
  Vitest.expect(Diagnostics.appendExecution(entries, frame, 2.0, Some(false)))->same(entries)
  let failed = {...frame, contentFailures: [failure]}
  equal(
    Diagnostics.appendExecution(entries, failed, 3.0, None),
    entries->Array.concat([
      {
        kind: Diagnostics.ContentError,
        level: Error,
        time: 3.0,
        failures: [failure],
      },
    ]),
  )
})

check(
  "bounds execution and diagnostic histories independently while preserving arrival order",
  () => {
    let frame = {...frame(), cleared: true}
    let before =
      Array.fromInitializer(~length=100, Int.toFloat)->Array.reduce([], (entries, time) =>
        append(entries, InputError, time)->execution(frame, time)
      )
    let entries = execution(before, frame, 100.0)
    let times = (kind, entries: array<Diagnostics.entry>) =>
      entries->Array.filter(entry => entry.kind == kind)->Array.map(entry => entry.time)
    equal(times(InputError, entries), Array.fromInitializer(~length=100, Int.toFloat))
    equal(
      times(EngineExecution, entries),
      Array.fromInitializer(~length=100, index => Int.toFloat(index + 1)),
    )
    let entries = append(entries, Connected, 101.0)
    equal(entries->Array.length, 200)
    equal(times(EngineExecution, entries)->Array.length, 100)
    partial(at(entries, 0), {"kind": "inputError", "time": 1.0})
    partial(entries->Array.at(-1), {"kind": "connected", "time": 101.0})
    partial(at(before, 0), {"kind": "inputError", "time": 0.0})
  },
)

let privateAlert = (messageKey, dueMs): Frame.alert => {
  messageKey,
  dueMs,
  values: dict{"player": Replay.raw("Private name")},
}
let nameRequest: RuleTask.issuedPosition = {
  requestId: "query-A",
  issuedSequence: 4.0,
  expiresAtMs: 100.0,
  targetName: "Private target",
  maxAgeMs: 10.0,
  timeoutMs: 100.0,
}
check("shares bounded execution records with tests without retaining raw input or values", () => {
  let frame = frame()
  let empty = []
  Vitest.expect(execution(empty, frame, 0.0))->same(empty)
  let frame = {
    ...frame,
    sequence: Some(4.0),
    elapsedMs: 20.0,
    alerts: [privateAlert("warning", 10.0)],
    alertChanges: [
      Frame.Upsert({id: "owned", operation: Emitted, alert: privateAlert("ownedWarning", 15.0)}),
      Frame.Retract({id: "previous"}),
    ],
    positionRequests: [nameRequest],
    contentFailures: [failure],
  }
  let entries =
    Array.fromInitializer(~length=101, Int.toFloat)->Array.reduce(empty, (entries, time) =>
      execution(entries, frame, time)
    )
  equal(entries->Array.length, 100)
  equal(at(entries, 0).time, 1.0)
  let last = entries->Array.at(-1)->Option.getOrThrow
  partial(
    last,
    {"level": "error", "kind": "contentError", "execution": ExecutionRecord.executionRecord(frame)},
  )
  equal(EncounterDriver.json(entries)->String.includes("Private"), false)
  equal(
    last.execution->Option.map(record => record.changes),
    Some([
      Replay.raw({
        "id": "owned",
        "kind": "upsert",
        "alert": {"contentId": None, "messageKey": "ownedWarning", "dueMs": 15.0},
      }),
      Replay.raw({"id": "previous", "kind": "retract"}),
    ]),
  )
  equal(empty, [])
})

check("records query requirements without actor identifiers", () => {
  let request: RuleTask.issuedPosition = {
    requestId: "query-B",
    issuedSequence: 4.0,
    expiresAtMs: 100.0,
    actorIds: ["10FF0001"],
    maxAgeMs: 10.0,
    timeoutMs: 100.0,
    notBeforeMs: 15.0,
    required: ["heading", "health"],
  }
  let frame = {...frame(), positionRequests: [request]}
  let entries = execution([], frame, 20.0)
  equal(EncounterDriver.json(entries)->String.includes("10FF0001"), false)
  equal(
    at(entries, 0).execution->Option.map(record => record.requests),
    Some([
      {
        "requestId": "query-B",
        "issuedSequence": 4.0,
        "expiresAtMs": 100.0,
        "maxAgeMs": 10.0,
        "timeoutMs": 100.0,
        "notBeforeMs": 15.0,
        "required": ["heading", "health"],
        "selection": "actors",
      },
    ]),
  )
})

[Diagnostics.TimelineUnresolved, Diagnostics.TimelineSkipped]->Array.forEach(kind =>
  check("reports " ++ EncounterDriver.text(kind) ++ " as a warning", () =>
    equal(append([], kind, 1.0), [{"kind": kind, "level": "warning", "time": 1.0}])
  )
)

type arrival = {...Diagnostics.alert, kind: Diagnostics.kind}
@module("fast-check") external boolean: unit => Check.generator<bool> = "boolean"
@module("fast-check") external string: 'limits => Check.generator<string> = "string"
@module("fast-check") external record: 'generators => Check.generator<'value> = "record"
@module("fast-check") @variadic
external oneOf: array<Check.generator<'value>> => Check.generator<'value> = "oneof"
@module("fast-check")
external limitShrink: (Check.generator<'value>, int) => Check.generator<'value> = "limitShrink"
let level = kind =>
  switch kind {
  | Diagnostics.Connecting => "info"
  | Timeout => "warning"
  | InputError => "error"
  | _ => JsError.throwWithMessage("Unexpected history fixture kind")
  }
let alert = ({display, key, severity, time}: arrival): Diagnostics.alert => {
  display,
  key,
  severity,
  time,
}
let samples = (length, display, kind, severity) =>
  Array.fromInitializer(~length, (index): arrival => {
    display,
    key: Int.toString(index),
    kind,
    severity,
    time: Int.toFloat(index),
  })

check("retains the last 100 arrivals with metadata, without changing earlier histories", () => {
  let arrival: Check.generator<arrival> = record({
    "display": boolean(),
    "key": string({"maxLength": 20}),
    "kind": Check.constants([Diagnostics.Connecting, Diagnostics.Timeout, Diagnostics.InputError]),
    "severity": Check.constants([
      None,
      Some(Diagnostics.InfoAlert),
      Some(Diagnostics.Alert),
      Some(Diagnostics.Alarm),
    ]),
    "time": Check.integer({"min": 0.0, "max": 1000.0}),
  })
  // Bound shrinking while retaining long histories in the generator.
  let generated = limitShrink(
    oneOf([
      Check.array(arrival, {"maxLength": 20}),
      Check.array(arrival, {"minLength": 90, "maxLength": 140}),
    ]),
    100,
  )
  Check.verify(
    Check.property(generated, arrivals => {
      let (entries, alerts) = arrivals->Array.reduce(
        (freeze([]), freeze([])),
        ((entries, alerts), arrival) => {
          // Freeze retained histories so an accidental in-place update fails here.
          let entries = freeze(append(entries, arrival.kind, arrival.time))
          entries->Array.at(-1)->Option.forEach(entry => freeze(entry)->ignore)
          let alerts = freeze(Diagnostics.appendAlert(alerts, freeze(alert(arrival))))
          (entries, alerts)
        },
      )
      let expected = arrivals->Array.slice(~start=-100)
      equal(
        entries,
        expected->Array.map(({kind, time}) => {"kind": kind, "level": level(kind), "time": time}),
      )
      equal(alerts, expected->Array.map(alert))
    }),
    {
      "numRuns": 100,
      "examples": [
        [],
        samples(100, true, Timeout, Some(InfoAlert)),
        samples(101, false, InputError, None),
      ]->Array.map(sample => [sample]),
    },
  )
})
