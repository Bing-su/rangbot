module Compiler = EncounterCompiler
module Input = CombatInputFixture
module Driver = EncounterDriver
type state = {starts: int}
type signal = {text: string}
type chatContext = {state: state, event: signal}
type clock = {state: state}
type group = {id: string, eventGroup: string, events: unknown}
type requestRule = {...Compiler.trigger, request: unit => RuleTask.positionRequest}
type timedRule = {...Compiler.trigger, delayMs: float}
external group: group => Compiler.trigger = "%identity"
external request: requestRule => Compiler.trigger = "%identity"
external timed: timedRule => Compiler.trigger = "%identity"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@send external throwsPattern: (Vitest.matcher, RegExp.t) => unit = "toThrow"
@send external contains: (Vitest.matcher, unknown) => unit = "toContainEqual"
@module("vite-plus/test") @scope("expect")
external containing: 'value => unknown = "objectContaining"

let equal = LogTest.equal
let partial = EncounterScenario.partial
let text = text => dict{"code": Replay.raw("0038"), "text": Replay.raw(text)}
let ability = value => dict{"abilityId": Replay.raw(value)}
let warning: Compiler.alert = {messageKey: "warning"}
let catalog: ContentCatalog.sources = {
  en: "[messages]\nwarning=\"Warning\"",
  ko: "[messages]\nwarning=\"경고\"",
}
let boss: Input.actor = {id: "40000001", name: "Boss"}
let driver = (registration: Compiler.registration, id) =>
  Driver.create({encounter: Replay.raw(registration.encounter)}, id, None, None)
let enter = (run: Driver.driver) => run.next(Input.zone(1.0, 0.0, "123")->Driver.wire)->ignore
let cancelled = (run: Driver.driver) =>
  Vitest.expect(run.session.ruleTrace)->contains(
    containing({"ruleId": "query", "stage": "cancel", "reason": "trigger"}),
  )
let acceptedDriver = (~triggerId=Compiler.One("start"), ()) => {
  let task: Compiler.task = {cancelOn: Replay.raw({"triggerId": triggerId})}
  let track = ({state}: clock): state => {starts: state.starts + 1}
  let startChat = ({state, event}: chatContext): state => {
    if event.text == "invalid" {
      JsError.throwWithMessage("Invalid start")
    }
    {starts: state.starts + 1}
  }
  let registration = Compiler.compileEncounter(
    {
      id: "accepted-cancellation",
      zoneId: One("123"),
      initialState: Replay.raw((): state => {starts: 0}),
      triggers: [
        timed({
          id: "delayed",
          eventKind: "gameLog",
          match: text(["work", "start"]),
          delayMs: 100.0,
          task,
          alert: warning,
        }),
        request({
          id: "query",
          eventKind: "gameLog",
          match: text("query"),
          task,
          alert: warning,
          request: () => {actorIds: ["40000001"], maxAgeMs: 1000.0, timeoutMs: 5000.0},
        }),
        group({
          id: "start",
          eventGroup: "start",
          events: Replay.raw({
            "ActionEffect": {"match": {"abilityId": "1234"}, "updateState": track},
            "gameLog": {
              "match": {"code": "0038", "text": ["start", "ignored", "invalid"]},
              "condition": ({event}: chatContext) => event.text != "ignored",
              "suppressMs": 1000,
              "updateState": startChat,
            },
          }),
        }),
      ],
    },
    None,
    catalog,
  )
  let run = driver(registration, "accepted-cancellation")
  enter(run)
  run
}

[(0.0, true, "true"), (1000.0, false, "false")]->Array.forEach(((startAt, cancelled, label)) =>
  Vitest.verify("cancels only after an accepted start: " ++ label, () => {
    let run = acceptedDriver(~triggerId=Many(["start"]), ())
    run.log(startAt, "ChatLog 00:0038::start")->ignore
    run.log(1100.0, "ChatLog 00:0038::work")->ignore
    run.log(1150.0, "ChatLog 00:0038::start")->ignore
    equal(run.tick(1200.0).alerts->Array.length, cancelled ? 0 : 1)
    // The same receipt admits work for the new invocation.
    partial(run.tick(1250.0).alerts, [{"messageKey": "warning", "dueMs": 1250.0}])
    equal(run.session.logRuleTasks, [])
    equal(run.failures, [])
  })
)

["ignored", "invalid"]->Array.forEach(text =>
  Vitest.verify("keeps pending work after a rejected " ++ text ++ " start", () => {
    let run = acceptedDriver()
    run.log(100.0, "ChatLog 00:0038::work")->ignore
    run.log(150.0, "ChatLog 00:0038::" ++ text)->ignore
    partial(run.tick(200.0).alerts, [{"messageKey": "warning", "dueMs": 200.0}])
    equal(run.session.sharedState, {"starts": 0})
    equal(run.failures->Array.length, text == "invalid" ? 1 : 0)
  })
)

Vitest.verify("cancels an outstanding query and ignores its late reply", () => {
  let run = acceptedDriver()
  let request = run.request(Some(run.log(100.0, "ChatLog 00:0038::query")))
  run.log(100.0, "ChatLog 00:0038::work")->ignore
  run.log(200.0, "ChatLog 00:0038::start")->ignore
  equal(run.session.logRuleTasks->Array.length, 1)
  cancelled(run)
  run.reply(
    250.0,
    request,
    Positions({
      positions: [{actorId: "40000001", sampledAtMs: 240.0, x: 100.0, y: 100.0}],
    }),
  )->ignore
  equal(run.alerts, [])
  partial(run.tick(300.0).alerts, [{"messageKey": "warning", "dueMs": 300.0}])
  equal(run.failures, [])
})

Vitest.verify("rejects unknown cancellation triggers at session creation", () => {
  Vitest.expect(() => acceptedDriver(~triggerId=One("missing"), ()))->throws(
    "Unknown cancellation trigger missing",
  )
})

[
  Replay.raw({"oncePerRound": true}),
  Replay.raw({"oncePerRound": true, "key": () => "cue", "policy": "keepPending"}),
]->Array.forEach(task =>
  Vitest.verify("rejects an incompatible round task at session entry", () => {
    let encounter = {
      "zoneId": "123",
      "mechanicRounds": [{"groupId": "collection", "startOn": ["start"]}],
      "encounterLogRules": [
        Replay.raw({
          "id": "start",
          "on": {"eventKind": "StartsUsing", "match": {"abilityId": "1234"}},
        }),
        Replay.raw({
          "id": "collect",
          "groupId": "collection",
          "task": task,
          "on": {"eventKind": "StartsUsing", "match": {"abilityId": "1235"}},
        }),
      ],
    }
    Vitest.expect(() => CombatSession.create(Replay.raw(encounter), None))->throws("Invalid input")
  })
)

Vitest.verify("uses the authored group ID for expanded ActionEffect handlers", () => {
  let run = acceptedDriver()
  run.request(Some(run.log(100.0, "ChatLog 00:0038::query")))->ignore
  run.log(200.0, Input.action("1234", boss, None))->ignore
  equal(run.session.logRuleTasks, [])
  equal(run.session.sharedState, {"starts": 1})
  cancelled(run)
  equal(run.failures, [])
})

type on = {eventKind: string, match?: unknown}
type cancellation = {on: on, matches: unit => bool}
type keyedTask = {key: unit => string, cancelOn?: cancellation}
external asTask: keyedTask => Compiler.task = "%identity"
let compileCancellation = (~cancelOn=?, ()) => {
  let task = asTask({key: () => "warning", ?cancelOn})
  Compiler.compileEncounter(
    {
      id: "cancellation",
      zoneId: One("123"),
      triggers: [
        timed({
          id: "delayed",
          eventKind: "StartsUsing",
          match: ability("1234"),
          delayMs: 100.0,
          task,
          alert: warning,
        }),
      ],
    },
    None,
    {
      en: "[names]\nBoss=\"Boss\"\n[messages]\nwarning=\"Warning\"",
      ko: "[names]\nBoss=\"보스\"\n[messages]\nwarning=\"경고\"",
    },
  )
}

[
  Replay.raw(Null.null),
  Replay.raw(false),
  Replay.raw(42),
  Replay.raw([]),
  Replay.raw({"source": [Replay.raw("Boss"), Replay.raw(123)]}),
]->Array.forEach(invalid =>
  Vitest.verify(
    "rejects a malformed cancellation filter before name translation: " ++ Driver.json(invalid),
    () => {
      let on: on = {eventKind: "StartsUsing", match: invalid}
      Vitest.expect(
        () => compileCancellation(~cancelOn={on, matches: () => true}, ()),
      )->throwsPattern(/Invalid (input|log match)/)
    },
  )
)

Vitest.verify("distinguishes omitting the cancellation from omitting its event filter", () => {
  let run = driver(compileCancellation(), "no-cancellation")
  enter(run)
  run.log(10.0, Input.cast("1234", boss, None, None))->ignore
  run.log(20.0, Input.cast("5678", boss, None, None))->ignore
  partial(run.tick(110.0).alerts, [{"messageKey": "warning", "dueMs": 110.0}])
  let byKind = driver(
    compileCancellation(~cancelOn={on: {eventKind: "StartsUsing"}, matches: () => true}, ()),
    "unfiltered-cancellation",
  )
  enter(byKind)
  byKind.log(10.0, Input.cast("1234", boss, None, None))->ignore
  byKind.log(20.0, Input.action("5678", boss, None))->ignore
  equal(byKind.session.logRuleTasks->Array.length, 1)
  byKind.log(30.0, Input.cast("5678", boss, None, None))->ignore
  partial(byKind.session.ruleTrace, [{"stage": "cancel", "reason": "event"}])
  equal(byKind.tick(110.0).alerts, [])
})

["Boss", "보스"]->Array.forEach(name =>
  Vitest.verify("translates cancellation names and cancels at the deadline: " ++ name, () => {
    let registration = compileCancellation(
      ~cancelOn={
        on: {eventKind: "StartsUsing", match: Replay.raw({"abilityId": "5678", "source": "Boss"})},
        matches: () => true,
      },
      (),
    )
    let run = driver(registration, "cancellation")
    enter(run)
    let boss = {...boss, name}
    run.log(10.0, Input.cast("1234", boss, None, None))->ignore
    run.log(20.0, Input.cast("5678", {id: "40000002", name: "Other"}, None, None))->ignore
    equal(run.session.logRuleTasks->Array.length, 1)
    run.log(110.0, Input.cast("5678", boss, None, None))->ignore
    equal(run.session.logRuleTasks, [])
    partial(run.session.ruleTrace, [{"stage": "cancel", "reason": "event"}])
    run.tick(200.0)->ignore
    equal(run.alerts, [])
    equal(run.failures, [])
  })
)
