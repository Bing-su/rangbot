module Compiler = EncounterCompiler
module Driver = EncounterDriver
module Input = CombatInputFixture
module Alert = AlertPresentation

type local = {count?: int}
type shared = {count: int}
type tally = {total: int}
type observations = {seen?: int}
type localContext = {localState: local}
type observing = {localState: observations}
type countContext = {state: shared}
type tallyContext = {state: tally}
type mixedContext = {state: tally, localState: observations}
type gameLog = {text: string}
type logContext = {event: gameLog}
type castContext = {event: {"abilityId": string}}
type executionContext = {event: {"kind": string}}
type targetContext = {event: {"targetIndex": int}}
type territoryContext = {state: option<shared>, localState: local}
type continuation = {event: gameLog, localState: observations, state: tally}
type point = {mutable x: int}
type captured = {actor: {"generation": Null.t<float>}, points: array<point>, ready: bool}
type captureContext = {capture: captured}
type dictionary = dict<unknown>
type fieldsContext = {state: dictionary, localState: dictionary, capture: dictionary}

external nativeTrigger: unknown => Compiler.trigger = "%identity"
external publish: array<SessionFrame.alertChange> => array<Alert.change> = "%identity"
external alertList: array<SessionFrame.alert> => array<Alert.alert> = "%identity"
external frame: SessionTimelineCues.frame => TimelineState.frame = "%identity"
@val @scope("Object") external assign: (dict<unit>, 'base, 'patch) => unknown = "assign"
@new external date: float => Date.t = "Date"
@val external text: 'value => string = "String"
@val @scope("Number") external nan: float = "NaN"
@val @scope("Number") external maximum: float = "MAX_SAFE_INTEGER"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@send external throwsPattern: (Vitest.matcher, RegExp.t) => unit = "toThrow"
@send external contains: (Vitest.matcher, 'expected) => unit = "toContainEqual"
@send external same: (Vitest.matcher, 'expected) => unit = "toBe"
let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let test = Vitest.verify
let mapValues = map => map->Map.values->Array.fromIterator
let merge = (base, patch) => assign(dict{}, base, patch)
let raw = Replay.raw
let timeline = `timeline 2 "Trigger contracts" {
    start "GameLog" code="0038" line="start"
    wipe "GameLog" code="0038" line="wipe"
}
`
let catalogs: ContentCatalog.sources = {
  en: "[messages]\nwarning=\"Warning\"",
  ko: "[messages]\nwarning=\"Warning\"",
}
let zone = Input.zone(1.0, 0.0, "123")->raw
let chat = (sequence, elapsedMs, value) =>
  Input.log(sequence, elapsedMs, "ChatLog 00:0038::" ++ value)->raw
let tick = (sequence, elapsedMs) => Input.tick(sequence, elapsedMs)->raw
let rule = value => nativeTrigger(raw(value))
let forChat = (id, message, patch) =>
  nativeTrigger(
    merge({"id": id, "eventKind": "gameLog", "match": {"code": "0038", "text": message}}, patch),
  )
let baseline = (id, message) => forChat(id, message, dict{})
let warn = {"messageKey": "warning"}
let count = (value): shared => {count: value}
let countLocal = (value: local) => value.count->Option.getOr(0)
let seen = (value: observations) => value.seen->Option.getOr(0)
let compile = (id, triggers, ~initialize=?, ~source=?, ~catalogs=catalogs, ()) =>
  Compiler.compileEncounter(
    {id, zoneId: One("123"), triggers, initialState: ?initialize},
    source,
    catalogs,
  ).encounter
let run = (encounter, inputs) =>
  Driver.runEncounter(raw(encounter), inputs->Array.map(Driver.wire), None, None)
let receive = (encounter, message) => run(encounter, [zone, chat(2.0, 1.0, message)])
let values = alerts => alerts->Array.map((alert: SessionFrame.alert) => alert.values)
let due = alerts => alerts->Array.map((alert: SessionFrame.alert) => alert.dueMs)
let payload = (alert: SessionFrame.alert, name) =>
  alert.values->Option.flatMap(values => values->Dict.get(name))
let observations = (alerts, name) =>
  alerts->Array.map(alert => (alert.SessionFrame.dueMs, payload(alert, name)))
@get external scope: RuleTask.definition => string = "scope"

test(
  "defaults rules and groups to encounter scope while keeping shared and local state distinct",
  () => {
    let match = {"code": "0038", "text": "observe"}
    let increment = ({localState}: observing): observations => {seen: seen(localState) + 1}
    let counter = forChat(
      "counter",
      "observe",
      {
        "initialLocalState": (): observations => {seen: 0},
        "preRun": increment,
        "updateState": ({state}: tallyContext): tally => {total: state.total + 1},
        "postRun": ({state, localState}: mixedContext) =>
          {
            "state": {"total": state.total + 10},
            "localState": {"seen": seen(localState) + 10},
            "alerts": [
              {
                "messageKey": "warning",
                "values": {"shared": state.total, "local": seen(localState)},
              },
            ],
          },
      },
    )
    let grouped = rule({
      "id": "group-counter",
      "events": {
        "gameLog": {
          "match": match,
          "initialLocalState": (): observations => {seen: 100},
          "preRun": increment,
          "postRun": ({state, localState}: mixedContext) =>
            {
              "alerts": [
                {
                  "messageKey": "warning",
                  "values": {"shared": state.total, "local": seen(localState)},
                },
              ],
            },
        },
      },
    })
    let encounter = compile(
      "default-scope",
      [counter, grouped],
      ~initialize=raw((): tally => {total: 0}),
      (),
    )
    let result = run(encounter, [zone, chat(2.0, 1.0, "observe"), chat(3.0, 2.0, "observe")])
    equal(result.session.encounter.encounterLogRules->Array.map(scope), ["encounter", "encounter"])
    equal(
      result.frames->Array.flatMap(frame => values(frame.alerts)),
      [
        {"shared": 1, "local": 1},
        {"shared": 11, "local": 101},
        {"shared": 12, "local": 12},
        {"shared": 22, "local": 102},
      ],
    )
    equal(result.session.sharedState, {"total": 22})
  },
)

test("rejects an event group whose event kinds declare no handlers", () => {
  let empty = rule({
    "id": "empty",
    "events": {"StartsUsing": [], "StartsUsingExtra": []},
  })
  Vitest.expect(() => compile("empty-event-group", [empty], ()))->throws(
    "Event group requires at least one handler: empty",
  )
})

test("handles an action once while delivering every target row in input order", () => {
  let caster: Input.actor = {id: "400000AB", name: "Boss"}
  let execution = rule({
    "id": "execution",
    "events": {
      "ActionExecution": {
        "match": {"abilityId": "A001"},
        "alert": warn,
        "resolve": ({event}: executionContext) => {"observation": event["kind"]},
      },
    },
  })
  let target = rule({
    "id": "target",
    "eventKind": "ActionEffect",
    "match": {"abilityId": "A001"},
    "alert": warn,
    "resolve": ({event}: targetContext) => {"observation": event["targetIndex"]},
  })
  let encounter = compile("execution-and-target", [execution, target], ())
  let action = (sequence, elapsedMs, actionSequence, ~targetIndex=?, ()) => {
    let options: Input.aim = switch targetIndex {
    | None => {actionSequence: actionSequence}
    | Some(targetIndex) => {actionSequence, targetIndex, targetCount: 3.0}
    }
    Input.log(sequence, elapsedMs, Input.action("A001", caster, Some(options)))->raw
  }
  let result = run(
    encounter,
    [
      zone,
      action(2.0, 10.0, "AA", ~targetIndex=1.0, ()),
      action(3.0, 20.0, "AB", ()),
      action(4.0, 30.0, "000000aa", ()),
      action(5.0, 40.0, "AA", ~targetIndex=2.0, ()),
      Input.log(6.0, 50.0, "Territory 01:123:Again")->raw,
      action(7.0, 60.0, "AA", ~targetIndex=2.0, ()),
    ],
  )
  equal(
    observations(result.alerts, "observation"),
    [
      (10.0, raw("ActionExecution")),
      (10.0, raw(1)),
      (20.0, raw("ActionExecution")),
      (20.0, raw(0)),
      (30.0, raw(0)),
      (40.0, raw(2)),
      (60.0, raw("ActionExecution")),
      (60.0, raw(2)),
    ]->Array.map(((at, value)) => (at, Some(value))),
  )
  equal(result.failures, [])
  Vitest.expect(() =>
    CombatSession.create(
      raw({
        "zoneId": "123",
        "encounterLogRules": [
          {
            "id": "invalid-target",
            "on": {"eventKind": "ActionExecution", "match": {"targetIndex": 0}},
          },
        ],
      }),
      None,
    )
  )->throws("Invalid log match field or value")
})

let collect = {"code": "0038", "text": "collect"}
let increase = ({localState}: localContext) => count(countLocal(localState) + 1)
test("rejects a collector that also schedules work", () => {
  let encounter = raw({
    "zoneId": "123",
    "encounterLogRules": [
      {
        "id": "mixed",
        "groupId": "assignment",
        "on": {"eventKind": "StartsUsing", "match": {"abilityId": "1234"}},
        "collect": increase,
        "delayMs": 100,
      },
    ],
  })
  Vitest.expect(() => CombatSession.create(encounter, None))->throws("Invalid input")
})

let resolve = ({localState}: localContext) => count(countLocal(localState))
test("a collector condition filters updates without blocking the reaction", () => {
  let group = rule({
    "id": "filtered",
    "events": {
      "gameLog": [
        raw({
          "match": collect,
          "condition": ({localState}: localContext) => countLocal(localState) == 0,
          "collect": increase,
        }),
        raw({"match": collect, "alert": warn, "resolve": resolve}),
      ],
    },
  })
  let result = run(
    compile("filtered", [group], ()),
    [zone, chat(2.0, 1.0, "collect"), chat(3.0, 2.0, "collect")],
  )
  equal(observations(result.alerts, "count"), [(1.0, Some(1)), (2.0, Some(1))])
  equal(result.failures, [])
})

let eventGroup = (round, handlers) =>
  rule({
    "id": "collection",
    "round": round,
    "events": {"gameLog": handlers},
  })
test("opens a clean mechanic round and cancels its earlier work at receipt", () => {
  let independent = forChat("independent", "outside", {"delayMs": 15, "alert": warn})
  let collection = eventGroup(
    {"startOn": "open", "endOn": "close"},
    [
      raw({"match": collect, "preRun": increase}),
      raw({"match": collect, "delayMs": 10, "alert": warn, "resolve": resolve}),
    ],
  )
  let encounter = compile(
    "round-lifetime",
    [baseline("open", "open"), baseline("close", "close"), independent, collection],
    (),
  )
  let result = run(
    encounter,
    [
      zone,
      chat(2.0, 1.0, "collect"),
      chat(3.0, 2.0, "open"),
      chat(4.0, 4.0, "collect"),
      chat(5.0, 5.0, "collect"),
      chat(6.0, 9.0, "outside"),
      chat(7.0, 14.0, "open"),
      tick(8.0, 14.0),
      chat(9.0, 16.0, "collect"),
      tick(10.0, 26.0),
      chat(11.0, 27.0, "collect"),
      chat(12.0, 30.0, "close"),
      chat(13.0, 31.0, "collect"),
      tick(14.0, 50.0),
    ],
  )
  equal(observations(result.alerts, "count"), [(24.0, None), (26.0, Some(1))])
  equal(result.failures, [])
})

let schedule = {"key": () => "reminder", "oncePerRound": true}
test("admits one named schedule per round while continuing to collect observations", () => {
  let group = eventGroup(
    {"startOn": "open"},
    [
      raw({
        "match": collect,
        "preRun": increase,
        "delayMs": 3,
        "task": schedule,
        "alert": warn,
        "resolve": resolve,
      }),
      raw({"match": {"code": "0038", "text": "check"}, "alert": warn, "resolve": resolve}),
    ],
  )
  let encounter = compile("round-scheduler", [baseline("open", "open"), group], ())
  let result = run(
    encounter,
    [
      zone,
      chat(2.0, 1.0, "open"),
      chat(3.0, 2.0, "collect"),
      chat(4.0, 3.0, "collect"),
      tick(5.0, 5.0),
      chat(6.0, 6.0, "collect"),
      chat(7.0, 7.0, "check"),
      tick(8.0, 9.0),
      chat(9.0, 10.0, "open"),
      chat(10.0, 11.0, "collect"),
      tick(11.0, 14.0),
    ],
  )
  equal(observations(result.alerts, "count"), [(5.0, Some(2)), (7.0, Some(3)), (14.0, Some(1))])
  equal(result.failures, [])
})

test("leaves the round schedule available when an immediate task fails", () => {
  let handler = {
    "match": {"code": "0038", "text": ["invalid", "valid"]},
    "task": schedule,
    "alert": warn,
    "resolve": ({event}: logContext) => {"count": event.text == "invalid" ? nan : 1.0},
  }
  let encounter = compile(
    "round-scheduler-retry",
    [baseline("open", "open"), eventGroup({"startOn": "open"}, handler)],
    (),
  )
  let result = run(
    encounter,
    [
      zone,
      chat(2.0, 1.0, "open"),
      chat(3.0, 2.0, "invalid"),
      chat(4.0, 3.0, "valid"),
      chat(5.0, 4.0, "valid"),
    ],
  )
  partial(result.failures, [{"reason": "invalidResult"}])
  equal(observations(result.alerts, "count"), [(3.0, Some(1))])
})

test("preserves authored state and captures beyond the former field and text limits", () => {
  let key = "round:" ++ "x"->String.repeat(64)
  let content = "x"->String.repeat(257)
  let fields =
    Array.fromInitializer(~length=24, index => (Int.toString(index), raw(index)))->Dict.fromArray
  fields->Dict.set(key, raw(content))
  let collected = merge(fields, {"collected": true})
  let collect = forChat(
    "collect",
    "observe",
    {
      "initialLocalState": () => fields,
      "updateState": ({state}: fieldsContext) => merge(state, {"collected": true}),
      "capture": () => fields,
      "delayMs": 1,
      "alert": warn,
      "resolve": ({capture, localState}: fieldsContext) => {
        equal(capture, fields)
        equal(localState, fields)
        fields
      },
      "postRun": ({state, localState}: fieldsContext) => {"state": state, "localState": localState},
    },
  )
  let encounter = compile("authored-state", [collect], ~initialize=raw(() => fields), ())
  let {session} = run(encounter, [zone, chat(2.0, 1.0, "observe"), tick(3.0, 2.0)])
  equal(session.contentFailures, [])
  equal(session.sharedState, collected)
  equal(at(session.alerts, 0).values, fields)
})

type localPoints = {localState: captured}
test("isolates structured local snapshots across collection, delayed work and round resets", () => {
  let source: point = {x: 1}
  let initial = (): captured => {actor: {"generation": Null.null}, points: [source], ready: false}
  let received = []
  let collection = eventGroup(
    {"startOn": "open"},
    [
      raw({
        "match": collect,
        "initialLocalState": initial,
        "collect": ({localState}: localPoints) => {
          equal(LogTest.frozen(localState.actor), true)
          equal(LogTest.frozen(at(localState.points, 0)), true)
          received->Array.push((localState.ready, localState.points->Array.length))->ignore
          {...localState, points: localState.points->Array.concat([{x: 2}])}
        },
      }),
      raw({
        "match": collect,
        "preRun": ({localState}: localPoints) => {
          equal(LogTest.frozen(localState.points), true)
          {...localState, ready: true}
        },
        "delayMs": 5,
        "postRun": ({localState}: localPoints) => {
          source.x = 9
          equal(localState.ready, true)
          equal(at(localState.points, 0).x, 1)
          equal(LogTest.frozen(at(localState.points, 1)), true)
          {"localState": {...localState, points: [{x: 3}]}, "alerts": [warn]}
        },
      }),
    ],
  )
  let encounter = compile("structured-round", [baseline("open", "open"), collection], ())
  let result = run(
    encounter,
    [
      zone,
      chat(2.0, 1.0, "open"),
      chat(3.0, 2.0, "collect"),
      tick(4.0, 7.0),
      chat(5.0, 8.0, "collect"),
      chat(6.0, 9.0, "open"),
      chat(7.0, 10.0, "collect"),
    ],
  )
  equal(result.failures, [])
  equal(due(result.alerts), [7.0])
  equal(received, [(false, 1), (true, 1), (false, 1)])
})

[
  ("initialLocalState", raw({"initialLocalState": () => {"points": [nan]}})),
  ("delivery message", raw({"route": () => {"message": nan}, "postRun": () => None})),
  (
    "timer delay",
    raw({
      "postRun": () =>
        {"timers": [{"action": "after", "delayMs": 0, "capture": {"message": "due"}}]},
    }),
  ),
  (
    "timer capture",
    raw({
      "postRun": () => {"timers": [{"action": "keep", "delayMs": 10, "capture": {"message": nan}}]},
    }),
  ),
  ("collect", raw({"collect": () => {"points": [nan]}})),
  ("preRun", raw({"preRun": () => {"points": [nan]}})),
  ("postRun", raw({"postRun": () => {"localState": {"points": [nan]}}})),
  (
    "alert values",
    raw({"postRun": () => {"alerts": [{"messageKey": "warning", "values": {"ready": true}}]}}),
  ),
]->Array.forEach(((name, patch)) =>
  test("rejects malformed data in " ++ name, () => {
    let handler = merge({"match": collect}, patch)
    let trigger = rule({"id": "bad", "events": {"gameLog": handler}})
    let result = receive(compile("bad-snapshot", [trigger], ()), "collect")
    partial(result.failures, [{"reason": "invalidResult"}])
    equal(result.alerts, [])
    equal(result.session.logRuleState->InstanceStore.inspect->mapValues, [])
  })
)

test("copies and deeply freezes structured captures before scheduling", () => {
  let point: point = {x: 1}
  let captured: captured = {actor: {"generation": Null.null}, points: [point], ready: true}
  let seen = []
  let snapshot = forChat(
    "snapshot",
    "observe",
    {
      "capture": () => captured,
      "delayMs": ({capture}: captureContext) => {
        Vitest.expect(capture)->LogTest.negated->same(captured)
        equal(LogTest.frozen(capture.actor), true)
        equal(LogTest.frozen(capture.points), true)
        equal(LogTest.frozen(at(capture.points, 0)), true)
        point.x = 9
        1
      },
      "postRun": ({capture}: captureContext) => {
        seen->Array.push(capture)->ignore
        {"alerts": [warn]}
      },
    },
  )
  let encounter = compile("structured-capture", [snapshot], ())
  let result = run(encounter, [zone, chat(2.0, 1.0, "observe"), tick(3.0, 2.0)])
  equal(result.failures, [])
  equal(result.alerts->Array.length, 1)
  equal(seen, [{"actor": {"generation": Null.null}, "points": [{"x": 1}], "ready": true}])
  equal(point.x, 9)
})

[
  raw(None),
  raw(nan),
  raw(Float.Constants.positiveInfinity),
  raw(() => 1),
  raw(date(0.0)),
]->Array.forEach(value =>
  test("rejects non-JSON nested captures before committing receipt state: " ++ text(value), () => {
    let snapshot = forChat(
      "snapshot",
      "observe",
      {
        "updateState": () => count(1),
        "capture": () => {"nested": [value]},
        "alert": warn,
      },
    )
    let encounter = compile("invalid-capture", [snapshot], ~initialize=raw(() => count(0)), ())
    let result = receive(encounter, "observe")
    partial(result.failures, [{"reason": "invalidResult"}])
    equal(result.alerts, [])
    equal(result.session.sharedState, count(0))
    equal(result.session.logRuleTasks, [])
  })
)

test("emits and retracts a full alliance of owned alerts in one decision", () => {
  let ids = Array.fromInitializer(~length=24, index => "player:" ++ Int.toString(index))
  let emit = forChat(
    "warn-alliance",
    "observe",
    {
      "postRun": () => {"alerts": ids->Array.map(id => {"id": id, "messageKey": "warning"})},
    },
  )
  let clear = forChat(
    "clear-alliance",
    "clear",
    {
      "postRun": () => {"retract": ids, "cancelTasks": ids},
    },
  )
  let {frames} = run(
    compile("alliance-alerts", [emit, clear], ()),
    [zone, chat(2.0, 1.0, "observe"), chat(3.0, 2.0, "clear")],
  )
  let shown = Alert.presentAlerts([], at(frames, 1).alertChanges->publish)
  let cleared = Alert.presentAlerts(shown.visible, at(frames, 2).alertChanges->publish)
  equal(frames->Array.flatMap(frame => frame.contentFailures), [])
  equal(shown.visible->Array.length, 24)
  equal(cleared.visible, [])
})

test("keeps territory state across pulls without exposing uninitialized fight data", () => {
  let fight = forChat(
    "fight-count",
    "observe",
    {
      "scope": "encounter",
      "updateState": ({state}: countContext) => count(state.count + 1),
    },
  )
  let territory = rule({
    "id": "observe",
    "scope": "territory",
    "condition": ({state}: territoryContext) => {
      equal(state, None)
      true
    },
    "events": {
      "gameLog": {
        "match": {"code": "0038", "text": "observe"},
        "initialLocalState": () => count(0),
        "preRun": ({localState, state}: territoryContext) => {
          equal(state, None)
          count(countLocal(localState) + 1)
        },
        "postRun": ({localState, state}: territoryContext) => {
          equal(state, None)
          {"localState": localState}
        },
      },
    },
  })
  let encounter = compile(
    "territory-state",
    [fight, territory],
    ~initialize=raw(() => count(0)),
    ~source=timeline,
    (),
  )
  let {session, frames} = run(
    encounter,
    [
      zone,
      chat(2.0, 1.0, "observe"),
      chat(3.0, 2.0, "start"),
      chat(4.0, 3.0, "observe"),
      chat(5.0, 4.0, "wipe"),
      chat(6.0, 5.0, "observe"),
      chat(7.0, 6.0, "start"),
      chat(8.0, 7.0, "observe"),
    ],
  )
  equal(frames->Array.flatMap(frame => frame.contentFailures), [])
  let territory =
    session.logRuleState
    ->InstanceStore.inspect
    ->mapValues
    ->Array.find(entry => entry.ownerId == "territory")
  equal(territory->Option.map(entry => entry.localState), Some(count(4)))
  equal(session.sharedState, count(2))
})

[false, true]->Array.forEach(owned =>
  test("delivers dynamic audio-only alerts with owned=" ++ text(owned), () => {
    let audio = forChat(
      "audio",
      "warn",
      {
        "scope": "encounter",
        "postRun": () => {
          let alert = {
            "messageKey": "warning",
            "display": false,
            "durationMs": 2500,
            "speechKey": "warning",
          }
          {"alerts": [owned ? merge(alert, {"id": "audio"}) : raw(alert)]}
        },
      },
    )
    let current = receive(compile("dynamic-audio", [audio], ~source=timeline, ()), "warn").session
    let presented = Alert.presentAlerts([], current.alertChanges->publish)
    let announcements = current.alerts->alertList->Array.concat(presented.announce)
    equal(current.contentFailures, [])
    equal(presented.visible, [])
    partial(announcements, [{"display": false, "durationMs": 2500, "speechKey": "warning"}])
  })
)

[raw({"display": false}), raw({"durationMs": 0})]->Array.forEach(options =>
  test("rejects invalid dynamic alert settings " ++ Driver.json(options) ++ " atomically", () => {
    let invalid = forChat(
      "invalid",
      "warn",
      {
        "scope": "encounter",
        "postRun": () => {"localState": {"committed": 1}, "alerts": [merge(warn, options)]},
      },
    )
    let current = receive(compile("invalid-alert", [invalid], ~source=timeline, ()), "warn").session
    partial(current.contentFailures, [{"reason": "invalidResult"}])
    equal(current.alerts, [])
    equal(current.logRuleState->InstanceStore.inspect->mapValues, [])
  })
)

test("rejects missing parameters in dynamic nested branches before committing a decision", () => {
  let messages = "[messages]\nwarning=\"$t(target.{{target}})\"\n\"target.self\"=\"You\"\n\"target.other\"=\"{{player}}\""
  let warn = forChat(
    "warn",
    "warn",
    {
      "postRun": () =>
        {
          "state": {"committed": true},
          "alerts": [{"messageKey": "warning", "values": {"target": "other"}}],
        },
    },
  )
  let encounter = compile(
    "nested-contract",
    [warn],
    ~initialize=raw(() => {"committed": false}),
    ~source=timeline,
    ~catalogs={en: messages, ko: messages},
    (),
  )
  let current = receive(encounter, "warn").session
  equal(current.encounter.messageContract->Dict.get("warning"), Some(["player", "target"]))
  equal(current.sharedState, {"committed": false})
  equal(current.alerts, [])
  partial(current.contentFailures, [{"reason": "invalidResult"}])
})

[
  ("keepPending", true, "explicit key"),
  ("replacePending", true, "explicit key"),
  ("keepPending", false, "scope only"),
  ("replacePending", false, "scope only"),
]->Array.forEach(((policy, named, partition)) => {
  // Exhaust all burst sizes for each policy and key configuration.
  for size in 1 to 8 {
    let name =
      policy ++
      " pending work with " ++
      partition ++
      " collects all " ++
      Int.toString(size) ++ " events and rearms after delivery"
    test(name, () => {
      let task = named ? raw({"key": () => "pending", "policy": policy}) : raw({"policy": policy})
      let work = forChat(
        "collect",
        "collect",
        {
          "scope": "encounter",
          "initialLocalState": () => count(0),
          "preRun": increase,
          "delayMs": 10,
          "task": task,
          "alert": warn,
          "resolve": ({localState}: localContext) => localState,
        },
      )
      let encounter = compile("pending-policy", [work], ~source=timeline, ())
      let burst = Array.fromInitializer(
        ~length=size,
        index => chat(Int.toFloat(index + 2), Int.toFloat(index + 1), "collect"),
      )
      let last = Int.toFloat(size)
      let remainder = [
        tick(last +. 2.0, last +. 10.0),
        chat(last +. 3.0, last +. 11.0, "collect"),
        tick(last +. 4.0, last +. 21.0),
      ]
      let {alerts, session} = run(encounter, [zone]->Array.concat(burst)->Array.concat(remainder))
      let first = policy == "keepPending" ? 11.0 : last +. 10.0
      equal(observations(alerts, "count"), [(first, Some(size)), (last +. 21.0, Some(size + 1))])
      equal(session.contentFailures, [])
    })
  }
})

type timerMessage = First | Second | Last
type timerContext = {
  clock: RuleTask.clock<timerMessage>,
  capture: {"message": option<timerMessage>},
  event: gameLog,
}

test("timer reads use the earliest matching deadline and the logical delivery clock", () => {
  let readings = []
  let react = ({capture, clock, event}: timerContext) => {
    readings
    ->Array.push((clock.pending(First), clock.remaining(First), clock.remaining(Second)))
    ->ignore
    let timers: array<Mechanic.Timed.timer<timerMessage>> = switch (
      capture["message"],
      event.text,
    ) {
    | (None, "start") => [After(20.0, First), After(10.0, First), After(10.0, Second)]
    | _ => []
    }
    Mechanic.Timed.withTimers(dict{}, timers)
  }
  let trigger = forChat("timer", ["start", "observe"], {"postRun": react})
  let result = run(
    compile("timer-reads", [trigger], ()),
    [
      zone,
      chat(2.0, 1.0, "start"),
      chat(3.0, 6.0, "observe"),
      chat(4.0, 11.0, "observe"),
      tick(5.0, 50.0),
    ],
  )
  equal(result.failures, [])
  equal(
    readings,
    [
      (false, None, None),
      (true, Some(5.0), Some(5.0)),
      (true, Some(0.0), Some(0.0)),
      (true, Some(10.0), Some(0.0)),
      (true, Some(10.0), None),
      (false, None, None),
    ],
  )
})

test("mechanic timers share memory across inputs and chain from their logical deadline", () => {
  let start = ({capture}: timerContext) => {
    let timers: array<Mechanic.Timed.timer<timerMessage>> = switch capture["message"] {
    | None => [After(10.0, First), After(20.0, Second), Keep(5.0, First)]
    | Some(First) => [After(3.0, Last)]
    | _ => []
    }
    let alerts = capture["message"]->Option.isSome ? [warn] : []
    Mechanic.Timed.withTimers({"alerts": alerts}, timers)
  }
  let correct = () => Mechanic.Timed.withTimers(dict{}, [Cancel(Second)])
  let group = rule({
    "id": "paired",
    "events": {
      "gameLog": [
        raw({"match": {"code": "0038", "text": "start"}, "policyId": "start", "postRun": start}),
        raw({
          "match": {"code": "0038", "text": "correct"},
          "policyId": "correct",
          "postRun": correct,
        }),
      ],
    },
  })
  let result = run(
    compile("timer-chain", [group], ()),
    [zone, chat(2.0, 1.0, "start"), chat(3.0, 21.0, "correct"), tick(4.0, 21.0)],
  )
  equal(result.failures, [])
  equal(due(result.alerts), [11.0, 14.0])
  equal(result.session.logRuleTasks, [])
})

type keyedTimer = Reminder(string)
type keyedContext = {
  clock: RuleTask.clock<keyedTimer>,
  capture: {"message": option<keyedTimer>},
  event: gameLog,
}

test("timer identity includes the payload and mechanic instance", () => {
  let readings = []
  let react = ({event, capture, clock}: keyedContext) => {
    readings
    ->Array.push((clock.remaining(Reminder("left")), clock.remaining(Reminder("right"))))
    ->ignore
    switch capture["message"] {
    | Some(_) => Mechanic.Timed.withTimers({"alerts": [warn]}, [])
    | None =>
      let timers: array<Mechanic.Timed.timer<keyedTimer>> = switch event.text {
      | "a" => [After(10.0, Reminder("left")), After(12.0, Reminder("right"))]
      | "b" => [After(10.0, Reminder("left"))]
      | _ => [Replace(20.0, Reminder("left"))]
      }
      Mechanic.Timed.withTimers({"alerts": []}, timers)
    }
  }
  let rule = forChat(
    "timer",
    ["a", "b", "move"],
    {
      "instance": (event: gameLog) => event.text == "b" ? "b" : "a",
      "postRun": react,
    },
  )
  let result = run(
    compile("timer-instances", [rule], ()),
    [zone, chat(2.0, 1.0, "a"), chat(3.0, 2.0, "b"), chat(4.0, 3.0, "move"), tick(5.0, 23.0)],
  )
  equal(result.failures, [])
  equal(due(result.alerts), [12.0, 13.0, 23.0])
  equal(
    readings,
    [
      (None, None),
      (None, None),
      (Some(8.0), Some(10.0)),
      (None, None),
      (Some(10.0), None),
      (None, None),
    ],
  )
})

test("a deadline overflow rolls back earlier timer edits, memory and alerts", () => {
  let react = ({event, capture}: timerContext) =>
    switch capture["message"] {
    | Some(_) => Mechanic.Timed.withTimers({"alerts": [warn], "localState": count(2)}, [])
    | None if event.text == "start" =>
      Mechanic.Timed.withTimers({"alerts": [], "localState": count(1)}, [After(10.0, First)])
    | None =>
      Mechanic.Timed.withTimers(
        {"alerts": [warn], "localState": count(9)},
        [Cancel(First), After(maximum, Second)],
      )
    }
  let trigger = forChat("timer", ["start", "bad"], {"postRun": react})
  let result = run(
    compile("timer-rollback", [trigger], ()),
    [zone, chat(2.0, 1.0, "start"), chat(3.0, 2.0, "bad"), tick(4.0, 11.0)],
  )
  partial(result.failures, [{"reason": "invalidResult"}])
  partial(
    at(result.frames, 2).SessionFrame.logRuleState->InstanceStore.inspect->mapValues,
    [{"localState": {"count": 1}}],
  )
  equal(due(result.alerts), [11.0])
})

test("replaces an unnamed pending task only within its own instance", () => {
  let collect = forChat(
    "collect",
    ["first", "second"],
    {
      "instance": (event: gameLog) => event.text,
      "delayMs": 10,
      "task": {"policy": "replacePending"},
      "alert": warn,
    },
  )
  let encounter = compile("instance-pending", [collect], ~source=timeline, ())
  let result = run(
    encounter,
    [
      zone,
      chat(2.0, 1.0, "first"),
      chat(3.0, 2.0, "second"),
      chat(4.0, 3.0, "first"),
      tick(5.0, 13.0),
    ],
  )
  equal(due(result.alerts), [12.0, 13.0])
  equal(result.failures, [])
})

[("keepPending", 112.0), ("replacePending", 113.0)]->Array.forEach(((policy, managedDue)) =>
  test("keeps independent work alongside a group task with " ++ policy, () => {
    let actor: Input.actor = {id: "40000001", name: "Boss"}
    let mixed = rule({
      "id": "mixed",
      "events": {
        "gameLog": {"match": {"code": "0038", "text": "queue"}, "delayMs": 50, "alert": warn},
        "StartsUsing": {
          "match": {"abilityId": "1000"},
          "delayMs": 110,
          "task": {"policy": policy},
          "alert": warn,
        },
      },
    })
    let encounter = compile("mixed-policy", [mixed], ())
    let cast = Input.cast("1000", actor, None, None)
    let result = run(
      encounter,
      [
        zone,
        chat(2.0, 1.0, "queue"),
        raw(Input.log(3.0, 2.0, cast)),
        raw(Input.log(4.0, 3.0, cast)),
        chat(5.0, 4.0, "queue"),
        tick(6.0, 115.0),
      ],
    )
    equal(due(result.alerts), [51.0, 54.0, managedDue])
    equal(result.failures, [])
  })
)

test("reads a table value after the trigger matcher normalizes the authored ability ID", () => {
  let table = MatchTable.build(AbilityId, [("00008c81", "out")])
  let readsTable = rule({
    "id": "read-table",
    "eventKind": "StartsUsing",
    "match": {"abilityId": table.keys},
    "alert": warn,
    "resolve": ({event}: castContext) =>
      {"side": table.get(event["abilityId"])->Option.getOr("missing")},
  })
  let actor: Input.actor = {id: "40000001", name: "Boss"}
  let input = Input.log(2.0, 1.0, Input.cast("8C81", actor, None, None))->raw
  let result = run(compile("table-match", [readsTable], ()), [zone, input])
  equal(values(result.alerts), [{"side": "out"}])
  equal(result.failures, [])
  let mapLocations = MatchTable.build(Location, [("0a", "east"), ("0b", "west")])
  equal(mapLocations.get("0a"), Some("east"))
  equal(mapLocations.get("A"), Some("east"))
  equal(mapLocations.get("000B"), Some("west"))
})

test("normalizes authored and observed head marker IDs in matchTable", () => {
  let markers = MatchTable.build(MarkerId, [("4f", 1), ("0050", 2)])
  equal(markers.keys, ["004F", "0050"])
  equal(markers.get("004F"), Some(1))
  equal(markers.get("004f"), Some(1))
  equal(markers.get("4F"), Some(1))
  equal(markers.get("0051"), None)
})

test("rejects match table keys that become identical after normalization", () => {
  Vitest.expect(() =>
    MatchTable.build(AbilityId, [("A001", "left"), ("0000a001", "right")])
  )->throws("Duplicate abilityId in matchTable: A001")
})

[-1.0, 0.5, nan, Float.Constants.positiveInfinity, maximum]->Array.forEach(delayMs =>
  test(
    "rejects a dynamic delay of " ++ text(delayMs) ++ " without committing pre-run changes",
    () => {
      let observe = forChat(
        "observe",
        "observe",
        {
          "initialLocalState": () => count(0),
          "preRun": () => count(1),
          "updateState": () => count(1),
          "delayMs": () => delayMs,
          "alert": warn,
        },
      )
      let encounter = compile("invalid-delay", [observe], ~initialize=raw(() => count(0)), ())
      let current = receive(encounter, "observe").session
      partial(current.contentFailures, [{"reason": "invalidResult"}])
      equal(current.sharedState, count(0))
      equal(current.logRuleState->InstanceStore.inspect->mapValues, [])
      equal(current.logRuleTasks, [])
      equal(current.alerts, [])
    },
  )
)

["invalid", "exception"]->Array.forEach(failure =>
  test("isolates an " ++ failure ++ " initial state while the timeline runs", () => {
    let initialize = () => {
      if failure == "exception" {
        JsError.throwWithMessage("Initializer failed")
      }
      {"count": nan}
    }
    let observe = forChat("observe", "observe", {"alert": warn})
    let encounter = compile(
      "invalid-initial-state",
      [observe],
      ~initialize=raw(initialize),
      ~source=timeline,
      (),
    )
    let {session, frames} = run(
      encounter,
      [zone, chat(2.0, 1.0, "start"), chat(3.0, 2.0, "observe")],
    )
    let reason = failure == "invalid" ? "invalidResult" : "exception"
    Vitest.expect(frames->Array.flatMap(frame => frame.contentFailures))->contains({
      "hook": "initialState",
      "messageKey": "initialState",
      "reason": reason,
    })
    equal(session.sharedState, None)
    equal(session.alerts, [])
    equal(session.structured->Option.map(state => frame(state.frame).running), Some(true))
  })
)

test("rejects territory fight updates at the runtime boundary", () => {
  Vitest.expect(() =>
    CombatSession.create(
      raw({
        "zoneId": "123",
        "timeline": timeline,
        "initialState": () => count(0),
        "encounterLogRules": [
          {
            "id": "invalid",
            "scope": "territory",
            "on": {"eventKind": "GainsEffect"},
            "updateState": () => count(1),
          },
        ],
      }),
      None,
    )
  )->throwsPattern(/Territory rules/)
})

test("rejects a territory post-run fight replacement without committing its state", () => {
  let observe = forChat(
    "observe",
    "observe",
    {
      "scope": "territory",
      "postRun": () => {"localState": count(1), "state": count(99)},
    },
  )
  let encounter = compile(
    "invalid-territory-transition",
    [observe],
    ~initialize=raw(() => count(0)),
    ~source=timeline,
    (),
  )
  let current = receive(encounter, "observe").session
  partial(current.contentFailures, [{"reason": "invalidResult"}])
  equal(current.sharedState, dict{})
  equal(current.logRuleState->InstanceStore.inspect->mapValues, [])
})

[11, 20]->Array.forEach(tickMs =>
  test(
    "merges a delayed local update with the latest shared state at tick " ++ Int.toString(tickMs),
    () => {
      let counter = forChat(
        "counter",
        ["delay", "now"],
        {
          "preRun": ({localState}: observing): observations => {seen: seen(localState) + 1},
          "updateState": ({state}: tallyContext): tally => {total: state.total + 1},
          "delayMs": ({event}: logContext) => event.text == "delay" ? 10 : 0,
          "postRun": ({event, localState, state}: continuation) =>
            event.text == "delay"
              ? raw({"localState": {"seen": seen(localState) + 10}})
              : raw({"state": {"total": state.total + 20}}),
        },
      )
      let encounter = compile(
        "partial-updates",
        [counter],
        ~initialize=raw((): tally => {total: 0}),
        (),
      )
      let run = run(encounter, [zone, chat(2.0, 1.0, "delay"), chat(3.0, 2.0, "now")])
      let before = run.session
      let after = run.tick(Int.toFloat(tickMs))
      partial(before.logRuleState->InstanceStore.inspect->mapValues, [{"localState": {"seen": 2}}])
      partial(after.logRuleState->InstanceStore.inspect->mapValues, [{"localState": {"seen": 12}}])
      equal(after.sharedState, {"total": 22})
      equal(run.failures, [])
    },
  )
)

test("matches normalized collector effect IDs and rejects empty or ambiguous tables", () => {
  let effects = MatchTable.buildEffects([("00d24", "doom"), ("1044", "light")])
  equal(effects.keys, ["D24", "1044"])
  equal(effects.get("000D24"), Some("doom"))
  equal(effects.get("12A0"), None)
  Vitest.expect(() => MatchTable.buildEffects([]))->throws("at least one effect")
  Vitest.expect(() => MatchTable.buildEffects([("D24", 1), ("0d24", 2)]))->throws(
    "Duplicate effectId in matchTable: D24",
  )
})

test("a mapped absence is distinct from an unknown ability", () => {
  let table = EncounterDefinition.matchAbility([("A001", None), ("A002", Some("east"))])
  equal(table.get("a001"), Some(None))
  equal(table.get("A003"), None)
  equal(table.require("A001"), None)
  equal(table.require("A002"), Some("east"))
})

test("a delayed mapped cast keeps its cast value and reads state at delivery", () => {
  let boss = EncounterDefinition.enemy("Boss")
  let collect = boss.casts([("A001", 3)]).on("collect", Collect((_, n) => count(n)))
  let resolve = boss.casts([("A002", 2)]).on(
    "resolve",
    DecideAfter(
      n => Int.toFloat(n) *. 100.0,
      (state: shared, n) => EncounterDefinition.announce("warning", ~state=count(state.count + n)),
    ),
  )
  let encounter = compile(
    "mapped",
    [rule(collect), rule(resolve)],
    ~initialize=raw(() => count(0)),
    (),
  )
  let cast = (seq, at, id) =>
    Input.log(seq, at, Input.cast(id, {id: "40000001", name: "Boss"}, None, None))->raw
  let {frames, session} = run(
    encounter,
    [zone, cast(2.0, 10.0, "A002"), cast(3.0, 100.0, "A001"), tick(4.0, 209.0), tick(5.0, 210.0)],
  )
  equal(at(frames, 3).SessionFrame.alerts, [])
  equal(due(at(frames, 4).SessionFrame.alerts), [210.0])
  equal(session.sharedState, count(5))
})

test("cast definitions reject empty and ambiguous IDs before any rule uses them", () => {
  let boss = EncounterDefinition.enemy("Boss")
  Vitest.expect(() => boss.casts([]))->throws("at least one entry")
  Vitest.expect(() => boss.casts([("A001", 1), ("0000a001", 2)]))->throws(
    "Duplicate abilityId in matchTable: A001",
  )
})

test("enemy methods reject an empty ability selection", () => {
  let boss = EncounterDefinition.enemy("Boss")
  Vitest.expect(() => boss.cast("missing", [], EncounterDefinition.aoe()))->throws(
    "Missing ability IDs for Boss",
  )
})

test("tether tables distinguish optional lookup from a required matched ID", () => {
  let elements = EncounterDefinition.matchTethers([("f9", "fire"), ("011F", "lightning")])
  equal(elements.keys, ["00F9", "011F"])
  equal(elements.require("00f9"), "fire")
  equal(elements.require("11f"), "lightning")
  equal(elements.get("0001"), None)
  Vitest.expect(() => elements.require("0001"))->throws("Unmatched Tether.id in matchTable: 0001")
  Vitest.expect(() => EncounterDefinition.matchTethers([("F9", 1), ("00f9", 2)]))->throws(
    "Duplicate id in matchTable: 00F9",
  )
})

let namedReaction = (id, patch) =>
  merge(
    {
      "policyId": id,
      "match": {"code": "0038", "text": id},
      "preRun": increase,
      "alert": warn,
      "resolve": resolve,
    },
    patch,
  )

let groupedReactions = handlers => rule({"id": "shared", "events": {"gameLog": handlers}})

test("named reactions preserve each other's suppression deadlines while sharing evidence", () => {
  let group = groupedReactions([
    namedReaction("first", {"suppressMs": 10}),
    namedReaction("second", {"suppressMs": 20}),
    raw({"match": collect, "collect": increase}),
  ])
  let result = run(
    compile("two-clocks", [group], ()),
    [
      zone,
      chat(2.0, 1.0, "first"),
      chat(3.0, 2.0, "second"),
      chat(4.0, 3.0, "collect"),
      chat(5.0, 10.0, "first"),
      chat(6.0, 11.0, "first"),
      chat(7.0, 21.0, "second"),
      chat(8.0, 22.0, "second"),
    ],
  )
  equal(
    observations(result.alerts, "count"),
    [(1.0, Some(1)), (2.0, Some(2)), (11.0, Some(4)), (22.0, Some(5))],
  )
  equal(result.failures, [])
})

test("keep and replace use the trigger identity even when task keys coincide", () => {
  let group = groupedReactions([
    namedReaction(
      "replace",
      {"delayMs": 10, "task": {"key": () => "call", "policy": "replacePending"}},
    ),
    namedReaction("keep", {"delayMs": 20, "task": {"key": () => "call", "policy": "keepPending"}}),
  ])
  let result = run(
    compile("two-slots", [group], ()),
    [
      zone,
      chat(2.0, 1.0, "replace"),
      chat(3.0, 2.0, "keep"),
      chat(4.0, 3.0, "replace"),
      chat(5.0, 4.0, "keep"),
      tick(6.0, 30.0),
    ],
  )
  equal(observations(result.alerts, "count"), [(13.0, Some(4)), (22.0, Some(4))])
  equal(result.failures, [])
})

test("a named cancellation boundary only fires for its own accepted reaction", () => {
  let group = groupedReactions([
    namedReaction("wait", {"delayMs": 10, "task": {"cancelOn": {"triggerId": "stop"}}}),
    namedReaction("other", dict{}),
    namedReaction("stop", dict{}),
  ])
  let result = run(
    compile("named-boundary", [group], ()),
    [
      zone,
      chat(2.0, 1.0, "wait"),
      chat(3.0, 2.0, "other"),
      tick(4.0, 11.0),
      chat(5.0, 12.0, "wait"),
      chat(6.0, 13.0, "stop"),
      tick(7.0, 30.0),
    ],
  )
  equal(observations(result.alerts, "count"), [(2.0, Some(2)), (11.0, Some(2)), (13.0, Some(4))])
  equal(result.failures, [])
})

test("a new round clears every named deadline and reservation with its state", () => {
  let handler = id => namedReaction(id, {"task": schedule, "delayMs": 5, "suppressMs": 100})
  let group = eventGroup({"startOn": "open"}, [handler("first"), handler("second")])
  let result = run(
    compile("named-round", [baseline("open", "open"), group], ()),
    [
      zone,
      chat(2.0, 1.0, "open"),
      chat(3.0, 2.0, "first"),
      chat(4.0, 3.0, "second"),
      chat(5.0, 4.0, "open"),
      chat(6.0, 5.0, "first"),
      chat(7.0, 6.0, "second"),
      tick(8.0, 12.0),
    ],
  )
  equal(observations(result.alerts, "count"), [(10.0, Some(2)), (11.0, Some(2))])
  equal(result.failures, [])
})

test("rejects a cancellation name that identifies two different state owners", () => {
  let group = groupedReactions([namedReaction("other", dict{})])
  let encounter = compile("ambiguous", [baseline("other", "outside"), group], ())
  Vitest.expect(() => CombatSession.create(raw(encounter), None))->throws("Ambiguous trigger ID")
})

test("cancelTasks clears one reaction's work while the other reads its latest state", () => {
  let group = groupedReactions([
    namedReaction("first", {"delayMs": 10}),
    namedReaction("second", {"delayMs": 10}),
    raw({
      "policyId": "first",
      "match": {"code": "0038", "text": "withdraw"},
      "postRun": () => {"localState": {"count": 7}, "cancelTasks": true},
    }),
  ])
  let result = run(
    compile("withdraw-one", [group], ()),
    [
      zone,
      chat(2.0, 1.0, "first"),
      chat(3.0, 2.0, "second"),
      chat(4.0, 3.0, "withdraw"),
      tick(5.0, 15.0),
    ],
  )
  equal(observations(result.alerts, "count"), [(12.0, Some(7))])
  equal(result.failures, [])
})
