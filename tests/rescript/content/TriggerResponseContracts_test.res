module Driver = EncounterDriver
module Compiler = EncounterCompiler
module Alert = AlertPresentation
module Check = LogTest.Check
module Input = CombatInputFixture
type count = {count: int}
@get external recordedValues: Alert.alert => option<ContentRuntime.values> = "values"
external trigger: unknown => Compiler.trigger = "%identity"
external notes: array<SessionFrame.alertChange> => array<Alert.change> = "%identity"
@val @scope("Object") external merge: (dict<unit>, 'base, 'patch) => unknown = "assign"
@val @scope("Number") external maximum: float = "MAX_SAFE_INTEGER"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@module("fast-check")
external invalidBatchCases: (
  Check.generator<float>,
  Check.generator<float>,
  Check.generator<string>,
  (float, float, string) => unit,
) => Check.property = "property"
let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let test = Vitest.verify
let testAsync = Vitest.verifyAsync
let zone = Input.zone(1.0, 0.0, "123")->Replay.raw
let log = (sequence, elapsedMs, line) => Input.log(sequence, elapsedMs, line)->Replay.raw
let tick = (sequence, elapsedMs) => Input.tick(sequence, elapsedMs)->Replay.raw
let chat = (sequence, elapsedMs, ~message="warn", ()) =>
  log(sequence, elapsedMs, "ChatLog 00:0038::" ++ message)
let catalog: ContentCatalog.sources = {
  en: "[messages]\nwarning=\"Warning\"\nspoken=\"Move {{player}}\"",
  ko: "[messages]\nwarning=\"경고\"\nspoken=\"{{player}} 이동\"",
}
let warning = {"evaluate": () => {"alerts": [{"messageKey": "warning"}]}}
let fail = () => JsError.throwWithMessage("Callback failure")
let matchWarning = dict{"code": Replay.raw("0038"), "text": Replay.raw("warn")}
let declared = (id, triggers, ~initialize=?, ~timeline=?, ~source=catalog, ()) =>
  Compiler.compileEncounter(
    {id, zoneId: One("123"), triggers, initialState: ?initialize},
    timeline,
    source,
  ).encounter
let compile = (options, ~source=catalog, ()) => {
  let base: Compiler.trigger = {id: "warning", eventKind: "gameLog", match: matchWarning}
  let rule = merge(dict{}, base, options)->trigger
  declared(
    "responses",
    [rule],
    ~initialize=Replay.raw((): count => {count: 0}),
    ~timeline="timeline 2 \"Responses\" { start \"GameLog\" code=\"0038\" line=\"warn\"; wipe \"GameLog\" code=\"0038\" line=\"wipe\"; }",
    ~source,
    (),
  )
}
let run = (encounter, inputs) =>
  Driver.runEncounter(Replay.raw(encounter), inputs->Array.map(Driver.wire), None, None)
let once = encounter => run(encounter, [zone, chat(2.0, 1.0, ())])
let present = (visible, changes) => Alert.presentAlerts(visible, notes(changes))
type audibleOptions = {...Callouts.options, sound?: string}
external calloutOptions: audibleOptions => Callouts.options = "%identity"
let call = (key, options) => Callouts.callout(key, Some(calloutOptions(options)))
let reason = (current: SessionFrame.t, reason) =>
  partial(current.contentFailures, [{"reason": reason}])
let queryForPlayer = (maxAgeMs, timeoutMs): RuleTask.positionRequest => {
  actorIds: ["10000001"],
  maxAgeMs,
  timeoutMs,
}
let position = (at, x): PositionQuery.reply => Positions({
  positions: [{actorId: "10000001", sampledAtMs: at, x, y: 0.0}],
})

test("prepares catalog contracts without evaluating responses during compilation", () => {
  let calls = ref(0)
  let evaluate = () => {
    calls := calls.contents + 1
    {"alerts": [{"messageKey": "warning", "speechKey": "spoken", "values": {"player": "Player"}}]}
  }
  let encounter = compile({"response": {"evaluate": evaluate}}, ())
  equal(calls.contents, 0)
  partial(
    CombatSession.create(Replay.raw(encounter), None).encounter.messageContract,
    {
      "warning": [],
      "spoken": ["player"],
    },
  )
  let current = once(encounter).session
  equal(calls.contents, 1)
  equal(current.contentFailures, [])
  partial(current.alerts, [{"messageKey": "warning", "speechKey": "spoken"}])
})

["alert", "resolve", "outputId"]->Array.forEach(field =>
  test("rejects response combined with " ++ field, () => {
    let conflict = Dict.fromArray([(field, Replay.raw(dict{})), ("response", Replay.raw(warning))])
    Vitest.expect(() => compile(conflict, ()))->throws("cannot be combined")
  })
)

test("validates required parameters when a shared factory overrides its speech key", () => {
  let response = Responses.responses.aoe(Some({speechKey: "spoken"}))
  let current = once(compile({"response": response}, ())).session
  partial(current.encounter.messageContract, {"global.aoe": [], "spoken": ["player"]})
  reason(current, "invalidResult")
  equal(current.alerts, [])
})

[("en", "Warning", "Move Player"), ("ko", "경고", "Player 이동")]->Array.forEach(((
  language,
  display,
  speech,
)) =>
  testAsync("renders independent display and speech keys in " ++ language, async () => {
    let encounter = compile(
      {
        "postRun": () =>
          {
            "alerts": [
              call(
                "warning",
                {
                  id: "move",
                  speechKey: "spoken",
                  values: dict{"player": Text("Player")},
                },
              ),
            ],
          },
      },
      (),
    )
    let run = once(encounter)
    let shown = present([], run.changes)
    let i18n = await ContentRuntime.createI18n(language, ContentCatalog.readCatalogs(catalog))
    let render = (key, alert) =>
      ContentRuntime.translate(i18n, key, Some({values: ?recordedValues(alert)}))
    partial(
      shown.visible->Array.map(alert => render(Alert.messageKey(alert), alert)),
      [{"kind": "translated", "text": display}],
    )
    partial(
      shown.announce->Array.map(alert => render(Alert.speechKey(alert)->Option.getOr(""), alert)),
      [{"kind": "translated", "text": speech}],
    )
    equal(run.failures, [])
  })
)

test("rejects a response without an evaluate callback", () => {
  Vitest.expect(() => compile({"response": {"evaluate": "callback"}}, ()))->throws("Invalid input")
})

test("rejects unknown static display and speech keys during compilation", () => {
  Vitest.expect(() => compile({"alert": {"messageKey": "missing"}}, ()))->throws(
    "Unknown alert message",
  )
  Vitest.expect(() =>
    compile({"alert": {"messageKey": "warning", "speechKey": "missing"}}, ())
  )->throws("Unknown alert message")
})

test("resolves long message keys from the catalog without per-rule declarations", () => {
  let key = "k"->String.repeat(65)
  let source = "[messages]\nwarning=\"Warning\"\n" ++ key ++ "=\"Warning\""
  let current = once(
    compile(
      {"response": {"evaluate": () => {"alerts": [{"messageKey": key}]}}},
      ~source={en: source, ko: source},
      (),
    ),
  ).session
  partial(current.alerts, [{"messageKey": key}])
  equal(current.contentFailures, [])
})

[
  Replay.raw({"alerts": [{"messageKey": "spoken"}]}),
  Replay.raw({"alerts": [{"messageKey": "warning", "speechKey": "spoken"}]}),
  Replay.raw({"alerts": [{"messageKey": "undeclared"}]}),
  Replay.raw({
    "alerts": [{"messageKey": "warning", "values": {"value": Float.Constants.positiveInfinity}}],
  }),
  Replay.raw({"alerts": [{"messageKey": "warning", "values": dict{"": "empty key"}}]}),
  Replay.raw({"state": {"count": 99}}),
  Replay.raw({"state": None}),
  Replay.raw({"retract": ["owned"]}),
  Replay.raw({"alerts": [{"messageKey": "warning", "durationMs": 0}]}),
  Replay.raw({
    "alerts": [{"id": "same", "messageKey": "warning"}, {"id": "same", "messageKey": "warning"}],
  }),
]->Array.forEach(selection =>
  test(
    "rejects invalid response selection " ++
    Driver.json(selection) ++ " without committing completion state",
    () => {
      let current = once(
        compile(
          {
            "response": {"evaluate": () => selection},
            "postRun": () => {"state": {"count": 1}},
          },
          (),
        ),
      ).session
      reason(current, "invalidResult")
      equal(current.alerts, [])
      equal(current.sharedState, {"count": 0})
    },
  )
)

[
  Replay.raw({"alerts": [{"messageKey": "warning"}]}),
  Replay.raw({"localState": true}),
  Replay.raw({"localState": {"invalid": Float.Constants.positiveInfinity}}),
  Replay.raw(Null.null),
]->Array.forEach(completion =>
  test(
    "rejects invalid completion " ++
    Driver.json(completion) ++ " without delivering the selected alert",
    () => {
      let current = once(compile({"response": warning, "postRun": () => completion}, ())).session
      reason(current, "invalidResult")
      equal(current.alerts, [])
    },
  )
)

["response", "completion"]->Array.forEach(stage =>
  test("reports a " ++ stage ++ " exception without partial output", () => {
    let options =
      stage == "response"
        ? Replay.raw({"response": {"evaluate": fail}})
        : Replay.raw({"response": warning, "postRun": fail})
    let current = once(compile(options, ())).session
    reason(current, "exception")
    equal(current.alerts, [])
  })
)

type evidenceContext = {world: WorldState.queries, capture: {"value": int}}
test("evaluates once at the deadline with current evidence and original capture", () => {
  let calls = []
  let response = {
    "evaluate": ({world, capture}: evidenceContext) => {
      calls->Array.push("response")->ignore
      let player = world.primaryPlayer()->Option.mapOr("unknown", player => player.id)
      {
        "alerts": [
          {"messageKey": "spoken", "values": {"player": player, "captured": capture["value"]}},
        ],
      }
    },
  }
  let encounter = compile(
    {
      "response": response,
      "capture": () => {"value": 7},
      "delayMs": 10,
      "postRun": () => {
        calls->Array.push("completion")->ignore
        {"state": {"count": 1}}
      },
    },
    (),
  )
  let run = run(
    encounter,
    [
      zone,
      chat(2.0, 1.0, ()),
      log(3.0, 5.0, "ChangePrimaryPlayer 02:10FF0001:Player"),
      tick(4.0, 11.0),
    ],
  )
  equal(at(run.frames, 1).alerts, [])
  equal(calls, ["response", "completion"])
  partial(run.session.alerts, [{"dueMs": 11, "values": {"player": "10FF0001", "captured": 7}}])
  equal(run.session.sharedState, {"count": 1})
})

[
  ("sourceLost", Replay.raw({"kind": "sourceLost", "elapsedMs": 5, "sequence": 3})),
  ("reset", Replay.raw({"kind": "reset", "elapsedMs": 5, "sequence": 3})),
  ("zone", log(3.0, 5.0, "Territory 01:456:Other")),
  ("wipe", chat(3.0, 5.0, ~message="wipe", ())),
]->Array.forEach(((kind, invalidation)) =>
  test("cancels delayed responses on " ++ kind, () => {
    let calls = ref(0)
    let evaluate = () => {
      calls := calls.contents + 1
      warning["evaluate"]()
    }
    let current = run(
      compile({"response": {"evaluate": evaluate}, "delayMs": 10}, ()),
      [zone, chat(2.0, 1.0, ()), invalidation, tick(4.0, 11.0)],
    ).session
    equal(calls.contents, 0)
    equal(current.alerts, [])
  })
)

let count = max => Check.integer({"min": 0.0, "max": max})
test(
  "preserves the order of generated response batches, including empty and alliance-sized outputs",
  () => {
    Check.verify(
      Check.property(count(48.0), count => {
        let length = Float.toInt(count)
        let encounter = compile(
          {
            "response": {
              "evaluate": () =>
                {
                  "alerts": Array.fromInitializer(
                    ~length,
                    index => {"messageKey": "warning", "values": {"index": index}},
                  ),
                  "diagnostic": "insufficientEvidence",
                },
            },
          },
          (),
        )
        let current = once(encounter).session
        equal(
          current.alerts->Array.map(alert => alert.values),
          Array.fromInitializer(~length, index => {"index": index}),
        )
        equal(current.contentFailures, [])
        partial(current.ruleTrace, [{"reason": "insufficientEvidence"}])
      }),
      {"numRuns": 50, "examples": [[0.0], [1.0], [2.0], [24.0], [48.0]]},
    )
  },
)

test(
  "rejects an invalid alert anywhere in a response batch without committing valid siblings or completion state",
  () => {
    Check.verify(
      invalidBatchCases(count(24.0), count(24.0), Check.constants(["message", "duration"]), (
        count,
        slot,
        invalidKind,
      ) => {
        let length = Float.toInt(count)
        let valid = Array.fromInitializer(
          ~length,
          index =>
            Replay.raw({
              "id": "player:" ++ Int.toString(index),
              "messageKey": "warning",
            }),
        )
        let invalid =
          invalidKind == "message"
            ? Replay.raw({"id": "invalid", "messageKey": "undeclared"})
            : Replay.raw({"id": "invalid", "messageKey": "warning", "durationMs": 0})
        let index = min(Float.toInt(slot), length)
        let alerts =
          valid
          ->Array.slice(~end=index)
          ->Array.concat([invalid])
          ->Array.concat(valid->Array.slice(~start=index))
        let current = once(
          compile(
            {
              "response": {"evaluate": () => {"alerts": alerts}},
              "postRun": () => {"state": {"count": 1}},
            },
            (),
          ),
        ).session
        reason(current, "invalidResult")
        equal(current.alerts, [])
        equal(current.alertChanges, [])
        equal(current.outputOwners->Map.size, 0)
        equal(current.sharedState, {"count": 0})
      }),
      {
        "numRuns": 50,
        "examples": [
          (0.0, 0.0, "message"),
          (24.0, 0.0, "duration"),
          (24.0, 12.0, "message"),
          (24.0, 24.0, "duration"),
        ],
      },
    )
  },
)

test("keeps owned response updates on the existing correction-audio path", () => {
  let encounter = compile(
    {
      "response": {
        "evaluate": () =>
          {"alerts": [{"id": "owned", "messageKey": "warning", "speechKey": "warning"}]},
      },
    },
    (),
  )
  let {frames} = run(encounter, [zone, chat(2.0, 1.0, ()), chat(3.0, 2.0, ())])
  let first = present([], at(frames, 1).alertChanges)
  let second = present(first.visible, at(frames, 2).alertChanges)
  equal(first.announce->Array.length, 1)
  equal(second.visible->Array.length, 1)
  equal(second.announce, [])
})

type territoryContext = {event: {"code": string}, state: option<count>}
type fightContext = {state: count}
type queryContext = {query: option<PositionQuery.reply>}
type chatEvent = {"text": string}
type chatContext = {event: chatEvent}
type clock = {nowMs: float}

test("supports typed event groups and keeps territory response state unavailable", () => {
  let evaluate = ({event, state}: territoryContext) => {
    equal(event["code"], "0038")
    equal(state, None)
    warning["evaluate"]()
  }
  let group = Replay.raw({
    "id": "group",
    "scope": "territory",
    "events": {
      "gameLog": {
        "match": matchWarning,
        "response": {"evaluate": evaluate},
        "postRun": ({state}: territoryContext) => {
          equal(state, None)
          {"localState": {"completed": 1}}
        },
      },
    },
  })->trigger
  let current = once(
    declared("territory-response", [group], ~initialize=Replay.raw(() => {"count": 0}), ()),
  ).session
  partial(current.alerts, [{"messageKey": "warning"}])
  equal(current.contentFailures, [])
})

test("keeps condition, guard and suppression ahead of response evaluation", () => {
  let calls = ref(0)
  let evaluate = () => {
    calls := calls.contents + 1
    warning["evaluate"]()
  }
  let encounter = compile({"response": {"evaluate": evaluate}, "suppressMs": 10}, ())
  let {frames} = run(
    encounter,
    [zone, chat(2.0, 1.0, ()), chat(3.0, 10.0, ()), chat(4.0, 11.0, ())],
  )
  equal(calls.contents, 2)
  equal(frames->Array.map(frame => frame.alerts->Array.length), [0, 1, 0, 1])
  ["condition", "guard"]->Array.forEach(gate => {
    let options = Dict.fromArray([
      ("response", Replay.raw(warning)),
      (gate, Replay.raw(() => false)),
    ])
    let blocked = once(compile(options, ())).session
    equal(blocked.alerts, [])
    equal(blocked.contentFailures, [])
  })
})

test("reads typed shared state after admission and commits completion state once", () => {
  let rule = Replay.raw({
    "id": "count",
    "eventKind": "gameLog",
    "match": matchWarning,
    "updateState": ({state}: fightContext): count => {count: state.count + 1},
    "response": {
      "evaluate": ({state}: fightContext) =>
        {
          "alerts": [{"messageKey": "warning", "values": {"count": state.count}}],
        },
    },
    "postRun": ({state}: fightContext) => {"state": {"count": state.count + 10}},
  })->trigger
  let encounter = declared("response-state", [rule], ~initialize=Replay.raw(() => {"count": 0}), ())
  let run = run(encounter, [zone, chat(2.0, 1.0, ()), chat(3.0, 2.0, ())])
  equal(run.alerts->Array.map(alert => alert.values), [{"count": 1}, {"count": 12}])
  equal(run.session.sharedState, {"count": 22})
  equal(run.session.contentFailures, [])
})

test("waits for a successful watch result before evaluating a response", () => {
  let calls = ref(0)
  let evaluate = ({query}: queryContext) => {
    calls := calls.contents + 1
    let outcome = switch query {
    | Some(Positions(_)) => "positions"
    | Some(Distance(_)) => "distance"
    | Some(UnavailableReply(_)) => "unavailable"
    | None => "none"
    }
    {"alerts": [{"messageKey": "warning", "values": {"outcome": outcome}}]}
  }
  let until = ({query}: queryContext) =>
    switch query {
    | Some(Positions({positions})) =>
      positions->Array.get(0)->Option.mapOr(false, sample => sample.x == 1.0)
    | _ => false
    }
  let rule = Replay.raw({
    "id": "watch",
    "eventKind": "gameLog",
    "match": matchWarning,
    "request": () => queryForPlayer(10.0, 1000.0),
    "watch": {"intervalMs": 100, "timeoutMs": 1000, "until": until},
    "response": {"evaluate": evaluate},
  })->trigger
  let run = once(declared("response-watch", [rule], ()))
  run.reply(2.0, run.request(None), position(2.0, 0.0))->ignore
  equal(run.alerts, [])
  equal(calls.contents, 0)
  let retry = run.request(Some(run.tick(102.0)))
  run.reply(103.0, retry, position(103.0, 1.0))->ignore
  equal(calls.contents, 1)
  partial(run.alerts, [{"values": {"outcome": "positions"}}])
  equal(run.failures, [])
})

test("lets a completion retract an owned alert and cancel pending work in its rule", () => {
  let rule = Replay.raw({
    "id": "mechanic",
    "eventKind": "gameLog",
    "match": {"code": "0038", "text": ["own", "pending", "complete"]},
    "delayMs": ({event}: chatContext) => event["text"] == "pending" ? 10 : 0,
    "task": {"key": ({event}: chatContext) => event["text"] == "pending" ? "slow" : "immediate"},
    "response": {
      "evaluate": ({event}: chatContext) =>
        {"alerts": event["text"] == "complete" ? [] : [{"id": "owned", "messageKey": "warning"}]},
    },
    "postRun": ({event}: chatContext) =>
      event["text"] == "complete" ? Some({"retract": ["owned"], "cancelTasks": ["slow"]}) : None,
  })->trigger
  let encounter = declared("response-cancellation", [rule], ())
  let run = run(
    encounter,
    [
      zone,
      chat(2.0, 1.0, ~message="own", ()),
      chat(3.0, 2.0, ~message="pending", ()),
      chat(4.0, 3.0, ~message="complete", ()),
      tick(5.0, 12.0),
    ],
  )
  partial(at(run.frames, 1).alertChanges, [{"kind": "upsert", "operation": "emitted"}])
  partial(at(run.frames, 3).alertChanges, [{"kind": "retract"}])
  equal(run.session.alerts, [])
  equal(run.session.logRuleTasks, [])
})

test("publishes owned alert changes with one announcement across update and restoration", () => {
  let postRun = ({nowMs}: clock) =>
    nowMs == 3.0
      ? Replay.raw({"retract": ["owned"]})
      : Replay.raw({"alerts": [call("warning", {id: "owned", sound: "powerUp"})]})
  let encounter = compile({"postRun": postRun}, ())
  let {frames} = run(
    encounter,
    [zone, chat(2.0, 1.0, ()), chat(3.0, 2.0, ()), chat(4.0, 3.0, ()), chat(5.0, 4.0, ())],
  )
  let changes = index => at(frames, index).alertChanges
  partial(changes(1), [{"kind": "upsert", "operation": "emitted", "alert": {"sound": "powerUp"}}])
  partial(changes(2), [{"kind": "upsert", "operation": "updated", "alert": {"sound": None}}])
  partial(changes(3), [{"kind": "retract"}])
  partial(changes(4), [{"kind": "upsert", "operation": "restored", "alert": {"sound": None}}])
})

["postRun", "response"]->Array.forEach(hook =>
  test("preserves absolute expiry through sparse " ++ hook ++ " delivery", () => {
    let alerts = [call("warning", {expiresAtMs: 30.0, sound: "powerUp"})]
    let output =
      hook == "response"
        ? Replay.raw({"response": {"evaluate": () => {"alerts": alerts}}})
        : Replay.raw({"postRun": () => {"alerts": alerts}})
    let run = once(compile(merge(dict{}, output, {"delayMs": 10}), ()))
    run.tick(20.0)->ignore
    partial(
      run.alerts,
      [
        {
          "messageKey": "warning",
          "dueMs": 11,
          "durationMs": 19,
          "speechKey": "warning",
          "sound": "powerUp",
        },
      ],
    )
    equal(run.failures, [])
  })
)

[(10, Some(20)), (20, Some(10)), (30, None)]->Array.forEach(((replyAt, absoluteDuration)) =>
  test(
    "separates reply-relative duration and absolute expiry at " ++ Int.toString(replyAt) ++ " ms",
    () => {
      let encounter = compile(
        {
          "request": () => queryForPlayer(10.0, 100.0),
          "postRun": () =>
            {
              "alerts": [
                call("warning", {id: "relative", durationMs: 20.0}),
                call("warning", {id: "absolute", expiresAtMs: 30.0}),
              ],
            },
        },
        (),
      )
      let run = run(encounter, [zone, chat(2.0, 10.0, ())])
      equal(run.changes, [])
      run.reply(
        Int.toFloat(replyAt),
        run.request(None),
        position(Int.toFloat(replyAt), 1.0),
      )->ignore
      let {visible, announce} = present([], run.changes)
      let expected = [{"dueMs": replyAt, "durationMs": 20}]
      absoluteDuration->Option.forEach(
        duration => expected->Array.push({"dueMs": replyAt, "durationMs": duration})->ignore,
      )
      partial(visible, expected)
      equal(announce, visible)
      equal(run.failures, [])
    },
  )
)

[11, 20]->Array.forEach(expiresAt =>
  test(
    "silences expired output at " ++
    Int.toString(expiresAt) ++ " ms while committing completed mechanic state",
    () => {
      let run = once(
        compile(
          {
            "delayMs": 10,
            "postRun": () =>
              {
                "state": {"count": 1},
                "alerts": [
                  call("warning", {expiresAtMs: Int.toFloat(expiresAt), sound: "powerUp"}),
                ],
              },
          },
          (),
        ),
      )
      run.tick(20.0)->ignore
      equal(run.alerts, [])
      equal(run.changes, [])
      equal(run.session.sharedState, {"count": 1})
      equal(run.failures, [])
    },
  )
)

test("retracts an owned alert when its replacement has already expired", () => {
  let run = once(
    compile(
      {
        "postRun": ({nowMs}: clock) =>
          {
            "alerts": [call("warning", {id: "owned", expiresAtMs: nowMs == 1.0 ? 50.0 : 20.0})],
          },
      },
      (),
    ),
  )
  let shown = present([], run.session.alertChanges)
  run.log(20.0, "ChatLog 00:0038::warn")->ignore
  let cleared = present(shown.visible, run.session.alertChanges)
  equal(shown.visible->Array.length, 1)
  partial(run.session.alertChanges, [{"kind": "retract"}])
  equal(cleared, {"visible": [], "announce": []})
  equal(run.failures, [])
})

[
  Replay.raw({"expiresAtMs": 30.0, "durationMs": 10.0}),
  Replay.raw({"expiresAtMs": -1.0}),
  Replay.raw({"expiresAtMs": maximum +. 1.0}),
]->Array.forEach(invalid =>
  test(
    "rolls back a batch with invalid expiry " ++
    Driver.json(invalid) ++ " even when another output is valid",
    () => {
      let run = once(
        compile(
          {
            "postRun": () =>
              {
                "state": {"count": 1},
                "alerts": [
                  Replay.raw(Callouts.callout("warning", None)),
                  merge(dict{}, {"messageKey": "warning"}, invalid),
                ],
              },
          },
          (),
        ),
      )
      equal(run.alerts, [])
      equal(run.session.sharedState, {"count": 0})
      partial(run.failures, [{"reason": "invalidResult"}])
    },
  )
)

test(
  "prepares the entire output batch before retracting alerts or committing completion state",
  () => {
    let postRun = ({nowMs}: clock) =>
      nowMs == 1.0
        ? Replay.raw({"alerts": [call("warning", {id: "owned"})]})
        : Replay.raw({
            "state": {"count": 1},
            "retract": ["owned"],
            "alerts": [Callouts.callout("warning", None), call("warning", {durationMs: maximum})],
          })
    let run = once(compile({"postRun": postRun}, ()))
    let shown = present([], run.session.alertChanges)
    run.log(2.0, "ChatLog 00:0038::warn")->ignore
    equal(run.session.alerts, [])
    equal(run.session.alertChanges, [])
    equal(run.session.sharedState, {"count": 0})
    partial(run.failures, [{"reason": "exception"}])
    equal(present(shown.visible, run.session.alertChanges).visible, shown.visible)
  },
)

test("retains a pending task when its immediate replacement cannot construct every alert", () => {
  let rule = Replay.raw({
    "id": "warning",
    "eventKind": "gameLog",
    "match": matchWarning,
    "task": {"policy": "replacePending"},
    "updateState": ({state}: fightContext): count => {count: state.count + 1},
    "delayMs": ({nowMs}: clock) => nowMs == 1.0 ? 10 : 0,
    "postRun": ({nowMs}: clock) =>
      nowMs == 2.0
        ? Replay.raw({
            "alerts": [Callouts.callout("warning", None), call("warning", {durationMs: maximum})],
          })
        : Replay.raw({"alerts": [Callouts.callout("warning", None)], "state": {"count": 3}}),
  })->trigger
  let encounter = declared(
    "atomic-replacement",
    [rule],
    ~initialize=Replay.raw(() => {"count": 0}),
    (),
  )
  let run = run(encounter, [zone, chat(2.0, 1.0, ()), chat(3.0, 2.0, ())])
  partial(run.failures, [{"reason": "exception"}])
  equal(run.alerts, [])
  equal(run.session.sharedState, {"count": 1})
  partial(run.session.logRuleTasks, [{"sequence": 2, "dueMs": 11}])
  let settled = run.tick(11.0)
  partial(settled.alerts, [{"messageKey": "warning", "dueMs": 11}])
  equal(settled.sharedState, {"count": 3})
})

test("resolves nested choices once at delivery and completes a silent choice", () => {
  let selected = ref(0)
  let completed = ref(0)
  let response: Responses.response<unknown> = Choose(
    _ => {
      selected := selected.contents + 1
      Choose(_ => Silent)
    },
  )
  let postRun = _ => {
    completed := completed.contents + 1
    ({}: RuleTask.decision)
  }
  let encounter = compile({"response": response, "postRun": postRun}, ())
  equal(selected.contents, 0)
  let current = once(encounter).session
  equal(current.contentFailures, [])
  equal(current.alerts, [])
  equal(selected.contents, 1)
  equal(completed.contents, 1)
})

test("shared raidwide keeps decision-only options when bound to a cast", () => {
  let definition: EncounterDefinition.definition<unit> = {
    id: "owned-raidwide",
    zoneId: Zone("123"),
    triggers: [
      EncounterDefinition.enemy("Boss").cast(
        "cast",
        ["ABCD"],
        EncounterDefinition.aoe(~options={id: "raidwide", expiresAtMs: 5000.0}, ()),
      ),
    ],
  }
  let compiled = EncounterCompiler.compileEncounter(
    EncounterDefinition.compilerInput(definition),
    Some("timeline 2 \"Warnings\" {}"),
    catalog,
  )
  let cast = Input.cast("ABCD", {id: "40000001", name: "Boss"}, None, None)
  let result = run(compiled.encounter, [zone, log(2.0, 100.0, cast)])
  equal(result.failures, [])
  partial(result.changes, [{"kind": "upsert"}])
  partial(
    present([], result.changes).visible,
    [{"messageKey": "global.aoe", "dueMs": 100, "durationMs": 4900}],
  )
})

let compileWarnings = triggers => {
  let definition: EncounterDefinition.definition<unit> = {
    id: "warning-inputs",
    zoneId: Zone("123"),
    triggers,
  }
  Compiler.compileEncounter(
    EncounterDefinition.compilerInput(definition),
    Some("timeline 2 \"Warnings\" {}"),
    catalog,
  ).encounter
}

test("binds each deadline to its event and supplies the same event when choosing", () => {
  open! EncounterDefinition
  let encounter = compileWarnings([
    onCast(
      "cast",
      {abilityId: One("ABCD")},
      Choose(({event}) => event.castTimeMs == 1500.0 ? callout("warning") : Silent),
      ~delayMs=beforeCastEnds(500.0),
    ),
    onGainsEffect(
      "gain",
      {effectId: One("123")},
      Choose(({event}) => event.durationMs == 10000.0 ? callout("warning") : Silent),
      ~delayMs=beforeExpiry(500.0),
    ),
    enemy("Boss").hit(
      "hit",
      ["ABCD"],
      Choose(({event}) => event.targetIndex == 0.0 ? callout("warning") : Silent),
      ~targetIndex=0,
      ~delayMs=100.0,
    ),
    enemy("Boss").execute(
      "exec",
      ["ABCD"],
      Choose(({event}) => event.source == "Boss" ? callout("warning") : Silent),
    ),
  ])
  let boss = {CombatInputFixture.id: "40000001", name: "Boss"}
  let player = {CombatInputFixture.id: "10000001", name: "Player"}
  let (first, second) = Input.twoTargetRows("ABCD", boss, "8192")
  let result = run(
    encounter,
    [
      zone,
      log(2.0, 100.0, Input.cast("ABCD", boss, Some(player), None)),
      log(3.0, 110.0, Input.gain("123", boss, player, None, Some(10.0))),
      tick(4.0, 1100.0),
      log(5.0, 1600.0, first),
      log(6.0, 1601.0, second),
      tick(7.0, 9610.0),
    ],
  )
  equal(result.failures, [])
  equal(result.alerts->Array.map(alert => alert.dueMs), [1100.0, 1600.0, 1700.0, 9610.0])
})

test("rejects a deadline on the other event in a shared record before combat", () => {
  open! EncounterDefinition
  let hit = bindAbility({
    id: "hit",
    eventKind: ActionEffect,
    match: {abilityId: One("ABCD")},
    delayMs: beforeCastEnds(500.0),
    alert: authoredAlert("warning"),
  })
  let loss = bindEffect({
    id: "loss",
    eventKind: LosesEffect,
    match: {effectId: One("123")},
    delayMs: beforeExpiry(500.0),
    alert: authoredAlert("warning"),
  })
  Vitest.expect(() => compileWarnings([hit]))->throws("hit: incompatible deadline for Ability")
  Vitest.expect(() => compileWarnings([loss]))->throws(
    "loss: incompatible deadline for LosesEffect",
  )
})

test("direct and selected callouts preserve ownership, absolute expiry and message values", () => {
  open! EncounterDefinition
  let warning = callout(
    "spoken",
    ~options={
      id: "preview",
      expiresAtMs: 5000.0,
      values: dict{"player": "Alice"},
    },
  )
  let deliver = output => {
    let encounter = compileWarnings([enemy("Boss").cast("owned", ["ABCD"], output)])
    let cast = Input.cast("ABCD", {id: "40000001", name: "Boss"}, None, None)
    let result = run(encounter, [zone, log(2.0, 100.0, cast)])
    equal(result.failures, [])
    partial(result.changes, [{"kind": "upsert"}])
    present([], result.changes).visible
  }
  let direct = deliver(warning)
  equal(direct, deliver(Choose(_ => warning)))
  partial(direct, [{"messageKey": "spoken", "durationMs": 4900, "values": {"player": "Alice"}}])
})

test("checks known messages and invalid static fields before creating a session", () => {
  open! EncounterDefinition
  let boss = enemy("Boss")
  Vitest.expect(() =>
    compileWarnings([boss.cast("missing", ["ABCD"], callout("unknown", ~options={id: "preview"}))])
  )->throws("Unknown alert message")
  let static = alert =>
    bindAbility({
      id: "bad",
      eventKind: StartsUsing,
      match: {abilityId: One("ABCD")},
      alert,
    })
  Vitest.expect(() =>
    compileWarnings([static(authoredAlert("warning", ~options={id: "preview"}))])
  )->throws("warning-inputs/bad: id requires a delivered response or postRun")
  Vitest.expect(() =>
    compileWarnings([static(authoredAlert("warning", ~options={expiresAtMs: 5000.0}))])
  )->throws("warning-inputs/bad: expiresAtMs requires a delivered response or postRun")
})

test("an unindexed hit checks the recipient on each target row", () => {
  open! EncounterDefinition
  let encounter = compileWarnings([
    enemy("Boss").hit("mine", ["ABCD"], callout("warning"), ~condition=isTarget),
  ])
  let boss = {CombatInputFixture.id: "40000001", name: "Boss"}
  let (first, second) = Input.twoTargetRows("ABCD", boss, "8192")
  let result = run(
    encounter,
    [
      zone,
      log(2.0, 1.0, "ChangePrimaryPlayer 02:10000012:Second Player"),
      log(3.0, 100.0, first),
      log(4.0, 101.0, second),
    ],
  )
  equal(result.failures, [])
  equal(result.alerts->Array.map(alert => alert.dueMs), [101.0])
})

let memoryOf = (frame: SessionFrame.t) =>
  frame.logRuleState
  ->InstanceStore.inspect
  ->Map.values
  ->Array.fromIterator
  ->Array.map(row => row.localState)

let ownedResponse = (initial, options, ()) => {
  let handler = merge(dict{}, {"match": matchWarning}, options)
  let group = {"id": "owned", "initialLocalState": initial, "events": {"gameLog": handler}}
  declared("owned", [trigger(Replay.raw(group))], ())
}
test("keeps JSON locals through response completion, including false and null", () => {
  [
    Replay.raw(false),
    Replay.raw(0),
    Replay.raw(""),
    Replay.raw(Null.null),
    Replay.raw(["north"]),
    Replay.raw({"TAG": "Waiting", "_0": [1, 2]}),
  ]->Array.forEach(value => {
    let current = once(
      ownedResponse(
        () => true,
        {
          "response": warning,
          "postRun": () => {"localState": value},
        },
        (),
      ),
    ).session
    equal(current.contentFailures, [])
    equal(memoryOf(current), [value])
    equal(current.alerts->Array.length, 1)
  })
})

test("rejects invalid local output even with an initializer", () => {
  let current = once(
    ownedResponse(
      () => false,
      {
        "response": warning,
        "postRun": () => {"localState": Float.Constants.positiveInfinity},
      },
      (),
    ),
  ).session
  reason(current, "invalidResult")
  equal(current.alerts, [])
})

type trailContext = {localState: array<int>}
test("retains the previous immutable array when the next input appends", () => {
  let encounter = ownedResponse(
    () => [0],
    {
      "preRun": ({localState}: trailContext) =>
        localState->Array.concat([localState->Array.length]),
      "response": warning,
    },
    (),
  )
  let inputs = [zone, chat(2.0, 1.0, ()), chat(3.0, 2.0, ())]
  let checkFrames = () => {
    let driver = run(encounter, inputs)
    let old = memoryOf(at(driver.frames, 1))
    equal(old, [Replay.raw([0, 1])])
    equal(LogTest.frozen(old->Array.get(0)->Option.getOrThrow), true)
    equal(memoryOf(driver.session), [Replay.raw([0, 1, 2])])
  }
  checkFrames()
  checkFrames()
})
let _ = test("an omitted update retains the value and an explicit None clears it", () => {
  let seen = []
  let starts = ref(0)
  let group = Mechanic.make(
    ~id="optional",
    ~initial=() => {
      starts.contents = starts.contents + 1
      None
    },
    [
      MechanicHandler.handler(
        "gameLog",
        {
          match: matchWarning,
          postRun: ({localState}: Mechanic.context<option<int>, _>) => {
            seen->Array.push(localState)->ignore
            switch seen->Array.length {
            | 1 => {localState: Some(7)}
            | 3 => {localState: None}
            | _ => {}
            }
          },
        },
      ),
    ],
  )
  let encounter = declared("optional", [trigger(Replay.raw(group))], ())
  equal(starts.contents, 0)
  run(
    encounter,
    [zone, chat(2., 1., ()), chat(3., 2., ()), chat(4., 3., ()), chat(5., 4., ())],
  )->ignore
  equal(seen, [None, Some(7), Some(7), None])
})

test("an initializer alone does not widen an ordinary response", () => {
  let current = once(
    compile(
      {
        "initialLocalState": () => {"count": 0},
        "response": warning,
        "postRun": () => {"localState": true},
      },
      (),
    ),
  ).session
  reason(current, "invalidResult")
  equal(current.alerts, [])
})

test("a delayed response sees a later collection and can clear it", () => {
  let seen = []
  let group = Mechanic.make(
    ~id="later",
    ~initial=() => None,
    [
      MechanicHandler.handler(
        "gameLog",
        {
          match: matchWarning,
          preRun: _ => Some(1),
          delayMs: EncounterDefinition.Fixed(10.),
          response: warning,
          postRun: ({localState}: Mechanic.context<option<int>, _>) => {
            seen->Array.push(localState)->ignore
            {localState: None}
          },
        },
      ),
      MechanicHandler.handler(
        "gameLog",
        {
          match: dict{"code": Replay.raw("0038"), "text": Replay.raw("collect")},
          collect: _ => Some(2),
        },
      ),
    ],
  )
  let encounter = declared("later", [trigger(Replay.raw(group))], ())
  let result = run(
    encounter,
    [zone, chat(2., 1., ()), chat(3., 2., ~message="collect", ()), tick(4., 11.)],
  )
  equal(result.session.contentFailures, [])
  equal(seen, [Some(2)])
  equal(result.session.alerts->Array.length, 1)
  equal(memoryOf(at(result.frames, 1)), [Replay.raw(1)])
  equal(memoryOf(at(result.frames, 2)), [Replay.raw(2)])
  equal(memoryOf(result.session), [Replay.raw(None)])
})

test("a group factory is shared even when the second handler starts the row", () => {
  let starts = ref(0)
  let first = {
    "match": matchWarning,
    "response": warning,
    "postRun": ({localState}: Mechanic.context<int, _>) => {"localState": localState + 1},
  }
  let second = {
    "match": dict{"code": Replay.raw("0038"), "text": Replay.raw("other")},
    "collect": ({localState}: Mechanic.context<int, _>) => localState + 10,
  }
  let group = {
    "id": "shared",
    "initialLocalState": () => {
      starts.contents = starts.contents + 1
      0
    },
    "events": {"gameLog": [Replay.raw(first), Replay.raw(second)]},
  }
  let fight = declared("owners", [trigger(Replay.raw(group))], ())
  let rules = run(fight, []).session.encounter.encounterLogRules
  let plan = MechanicPlan.compile(rules)
  let firstRule = rules[0]->Option.getOrThrow
  let secondRule = rules[1]->Option.getOrThrow
  Vitest.expect(() =>
    MechanicPlan.compile([firstRule, {...secondRule, initialLocalState: () => Replay.raw(42)}])
  )->throws("Conflicting mechanic state")
  equal(plan->Array.map(handler => handler.ordinal), [0., 1.])
  equal((plan[0]->Option.getOrThrow).owner === (plan[1]->Option.getOrThrow).owner, true)
  equal(starts.contents, 0)
  let driver = run(fight, [zone, chat(2., 1., ~message="other", ()), chat(3., 2., ())])
  equal(driver.session.contentFailures, [])
  equal(memoryOf(driver.session), [Replay.raw(11)])
  equal(driver.session.alerts->Array.length, 1)
  equal(starts.contents, 1)
})

test("a handler cannot override a group factory", () => {
  Vitest.expect(() =>
    ownedResponse(() => 0, {"initialLocalState": () => 1, "response": warning}, ())
  )->throws("Multiple local owners")
})

test("a hand-written group with only handler factories retains record checks", () => {
  let handler = {
    "match": matchWarning,
    "initialLocalState": () => {"count": 0},
    "response": warning,
    "postRun": () => {"localState": true},
  }
  let group = {"id": "raw", "events": {"gameLog": handler}}
  let current = once(declared("legacy", [trigger(Replay.raw(group))], ())).session
  reason(current, "invalidResult")
  equal(current.alerts, [])
})

@val external omittedContract: unknown = "undefined"
test("a defaulted rule contract survives a second validation", () => {
  let read = v => ZodSchema.safeParse(SessionCodecs.localContract, v).data->Option.getOrThrow
  let fallback = read(omittedContract)
  equal(fallback === SessionCodecs.recordLocal.runtime, true)
  equal(read(Replay.raw(fallback)) === fallback, true)
})
