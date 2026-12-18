module Compiler = EncounterCompiler
module Driver = EncounterDriver
module Fields = PositionQueryFields
module Check = LogTest.Check
module Evidence = PositionEvidence

type queryContext = {query: option<Fields.outcome>}
type enabledState = {enabled: bool}
type enabledContext = {state: enabledState}
type stageState = {stage: int}
type stageContext = {state: stageState}
type eventContext = {event: {"text": string}}
type expiryContext = {lastQuery: option<Fields.outcome>, nowMs: float}
type actorCapture = {boss: Null.t<Evidence.reference>}
type worldContext = {world: Evidence.world}
type actorContext = {capture: actorCapture, world: Evidence.world, query: option<Fields.outcome>}

external trigger: unknown => Compiler.trigger = "%identity"
@val @scope("Object") external merge: (dict<unit>, 'base, 'patch) => unknown = "assign"
@val @scope("Number") external maximum: float = "MAX_SAFE_INTEGER"
@val @scope("Number") external infinity: float = "POSITIVE_INFINITY"
@val @scope("Number") external nan: float = "NaN"
@val external text: 'value => string = "String"
@send external hex: (int, @as(16) _) => string = "toString"
@send external contains: (Vitest.matcher, 'expected) => unit = "toContainEqual"
let test = Vitest.verify
let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let raw = Replay.raw
let sourceId = "positions"
let actorId = "10FF0001"
let timeline = `timeline 2 "Query" {
    start "GameLog" code="0038" line="start"
    phase first {
        step main {
            enter "GameLog" code="0038" line="start"
        }
    }
    phase second {
        step main {
            enter "GameLog" code="0038" line="next"
        }
    }
}
`
let catalog = "[messages]\nposition = \"{{outcome}}\""
let expiryCatalog = catalog ++ "\nexpired=\"{{last}}/{{at}}\""
let log = (sequence, elapsedMs, line) =>
  raw({
    "sourceId": sourceId,
    "sequence": sequence,
    "elapsedMs": elapsedMs,
    "imported": false,
    "kind": "log",
    "line": "[12:00:00.000] " ++ line,
  })
let chat = (sequence, at, line) => log(sequence, at, "ChatLog 00:0038::" ++ line)
let opening = [
  log(0.0, 0.0, "Territory 01:123:Query"),
  chat(1.0, 1.0, "start"),
  chat(2.0, 2.0, "query"),
]
let ordered = (kind, sequence, elapsedMs) =>
  raw({"sourceId": sourceId, "kind": kind, "sequence": sequence, "elapsedMs": elapsedMs})
let tick = (sequence, elapsedMs) => ordered("tick", sequence, elapsedMs)
let sample = (sampledAtMs, ~id=actorId, ~heading=?, ~health=?, ~bnpcId=?, ()): Fields.sample => {
  actorId: id,
  sampledAtMs,
  x: 1.0,
  y: 2.0,
  ?heading,
  ?health,
  ?bnpcId,
}
let positions = (positions, ~sampledAtMs=?, ()): PositionQuery.reply => Positions({
  positions,
  ?sampledAtMs,
})
let result = (sequence, elapsedMs, requestId, result: PositionQuery.reply) =>
  raw({
    "sourceId": sourceId,
    "sequence": sequence,
    "elapsedMs": elapsedMs,
    "kind": "positionQueryResult",
    "requestId": requestId,
    "result": result,
  })
let reply = (sequence, elapsedMs, sampledAtMs) =>
  result(sequence, elapsedMs, "2:0", positions([sample(sampledAtMs, ())], ()))
let request = (
  ~ids=[actorId],
  ~timeout=1000.0,
  ~required=?,
  ~lower=?,
  (),
): PositionQuery.request => {
  actorIds: ids,
  maxAgeMs: 10.0,
  timeoutMs: timeout,
  ?required,
  notBeforeMs: ?lower,
}
let outcome = query => query->Option.mapOr("none", Fields.kind)
let resolve = ({query}: queryContext) => {"outcome": outcome(query)}
let alert = {"messageKey": "position"}
let queryRule = {
  "id": "ask-position",
  "scope": "phase",
  "eventKind": "gameLog",
  "match": {"code": "0038", "text": "query"},
  "request": () => request(),
  "alert": alert,
  "resolve": resolve,
}
let configured = patch => merge(dict{}, queryRule, patch)->trigger
let compile = (
  triggers,
  ~id="position-query",
  ~source=Some(timeline),
  ~messages=catalog,
  ~initialize=?,
  (),
) =>
  Compiler.compileEncounter(
    {id, zoneId: One("123"), triggers, initialState: ?initialize},
    source,
    {en: messages, ko: messages},
  ).encounter
let baseline = () => compile([trigger(raw(queryRule))], ())
let run = (encounter, inputs) =>
  Driver.runEncounter(raw(encounter), inputs->Array.map(Driver.wire), Some(sourceId), None)
let continue = (encounter, additional) => run(encounter, opening->Array.concat(additional))
let frame = (run: Driver.driver, index) => at(run.frames, index)
let outcomes = (alerts: array<SessionFrame.alert>) =>
  alerts->Array.map(alert => alert.values->Option.flatMap(values => values->Dict.get("outcome")))
let firstValues = (run: Driver.driver) =>
  run.session.alerts->Array.get(0)->Option.flatMap(alert => alert.values)
let invalid = (run: Driver.driver) =>
  partial(run.session.contentFailures, [{"reason": "invalidResult"}])
let health = query =>
  query
  ->Fields.positions
  ->Option.flatMap(samples => samples->Array.get(0)->Option.flatMap(sample => sample.health))
let healthRatio = (health: Fields.health) => health.current /. health.maximum

[
  ([reply(3.0, 1002.0, 1001.0)], ["positions"]),
  ([reply(3.0, 20.0, 2.0)], []),
  ([reply(3.0, 20.0, 2.0), reply(4.0, 30.0, 30.0)], ["positions"]),
  ([reply(3.0, 20.0, 2.0), reply(4.0, 1003.0, 1003.0)], ["timeout"]),
  ([reply(3.0, 1003.0, 1003.0), reply(4.0, 1004.0, 1004.0)], ["timeout"]),
  ([chat(3.0, 50.0, "next"), reply(4.0, 51.0, 51.0)], []),
]->Array.forEachWithIndex(((inputs, expected), index) =>
  test(
    "only resumes an owned position query with a valid ordered reply " ++ Int.toString(index + 1),
    () => {
      let run = continue(baseline(), inputs)
      equal(
        frame(run, 2).positionRequests,
        [
          {
            "requestId": "2:0",
            "issuedSequence": 2,
            "expiresAtMs": 1002,
            "actorIds": [actorId],
            "maxAgeMs": 10,
            "timeoutMs": 1000,
          },
        ],
      )
      equal(outcomes(run.alerts), expected)
    },
  )
)

test("ignores the old position reply after an actor ID is reused", () => {
  let bossId = "40000001"
  let added = `AddCombatant 03:${bossId}:Boss:00:5A:0000:00::0:0:100:100:0:0:0:0:100:80:0:0`
  let lookup = Evidence.positionLookup({maxAgeMs: 10.0}).withQuery({
    maxAgeMs: 100.0,
    timeoutMs: 100.0,
  })
  let move = trigger(
    raw({
      "id": "move",
      "eventKind": "gameLog",
      "match": {"code": "0038", "text": "position"},
      "capture": ({world}: worldContext): actorCapture => {
        boss: world.actor(Some(bossId)).reference,
      },
      "request": ({capture, world}: actorContext) => lookup.request(world, capture.boss),
      "postRun": ({capture, world, query}: actorContext) =>
        switch lookup.sample(world, capture.boss, query) {
        | None => raw({"diagnostic": "insufficientEvidence"})
        | Some(sample) =>
          raw({"alerts": [{"messageKey": "position", "values": {"outcome": sample.x}}]})
        },
    }),
  )
  let encounter = compile([move], ~source=None, ())
  let run = Driver.encounterDriver({encounter: raw(encounter)}, sourceId, None, None)
  run.next(CombatInputFixture.zone(1.0, 0.0, "123")->Driver.wire)->ignore
  run.log(10.0, added)->ignore
  let requestOld = run.request(Some(run.log(100.0, "ChatLog 00:0038::position")))
  run.log(140.0, added)->ignore
  let bossSample = (sampledAtMs, x): Fields.sample => {actorId: bossId, sampledAtMs, x, y: x}
  let old = run.reply(160.0, requestOld, positions([bossSample(120.0, 42.0)], ()))
  partial(
    old.ruleTrace,
    [
      {"stage": "query", "reason": "positions"},
      {"stage": "resolve", "reason": "insufficientEvidence"},
    ],
  )
  equal(old.alerts, [])
  let requestNew = run.request(Some(run.log(200.0, "ChatLog 00:0038::position")))
  let fresh = run.reply(220.0, requestNew, positions([bossSample(210.0, 77.0)], ()))
  partial(fresh.alerts, [{"messageKey": "position", "dueMs": 220, "values": {"outcome": 77}}])
  equal(run.failures, [])
})

test("ignores an open query's reply after the mechanic starts a new round", () => {
  let openRound = trigger(
    raw({
      "id": "open",
      "eventKind": "gameLog",
      "match": {"code": "0038", "text": "open"},
    }),
  )
  let rules = trigger(
    raw({
      "id": "collection",
      "round": {"startOn": "open"},
      "events": {
        "gameLog": {
          "match": {"code": "0038", "text": "query"},
          "request": () => request(),
          "alert": alert,
          "resolve": resolve,
        },
      },
    }),
  )
  let encounter = compile([openRound, rules], ~source=None, ())
  let run = Driver.encounterDriver({encounter: raw(encounter)}, sourceId, None, None)
  run.log(0.0, "Territory 01:123:Query")->ignore
  run.log(1.0, "ChatLog 00:0038::open")->ignore
  let old = run.request(Some(run.log(2.0, "ChatLog 00:0038::query")))
  run.log(3.0, "ChatLog 00:0038::open")->ignore
  let fresh = run.request(Some(run.log(4.0, "ChatLog 00:0038::query")))
  run.reply(5.0, old, positions([sample(5.0, ())], ()))->ignore
  run.reply(6.0, fresh, positions([sample(6.0, ())], ()))->ignore
  run.tick(1004.0)->ignore
  partial(run.alerts, [{"dueMs": 6, "values": {"outcome": "positions"}}])
  equal(run.failures, [])
})

[
  ("positions", reply(4.0, 4.0, 4.0)),
  ("unavailable", result(4.0, 4.0, "2:0", UnavailableReply({}))),
  ("timeout", tick(4.0, 1003.0)),
]->Array.forEach(((name, input)) =>
  test("rechecks guard before postRun when a pending query returns " ++ name, () => {
    let calls = ref(0)
    let ask = configured({
      "guard": ({state}: enabledContext) => state.enabled,
      "postRun": () => {
        calls := calls.contents + 1
        dict{}
      },
    })
    let disable = trigger(
      raw({
        "id": "disable",
        "eventKind": "gameLog",
        "match": {"code": "0038", "text": "disable"},
        "updateState": (): enabledState => {enabled: false},
      }),
    )
    let encounter = compile(
      [ask, disable],
      ~initialize=raw((): enabledState => {enabled: true}),
      (),
    )
    let run = continue(encounter, [chat(3.0, 3.0, "disable"), input])
    equal(frame(run, 2).positionRequests->Array.length, 1)
    equal(run.session.alerts, [])
    equal(run.session.positionRequests, [])
    equal(run.session.contentFailures, [])
    equal(calls.contents, 0)
  })
)

[48, 629]->Array.forEach(count =>
  test(
    `resolves a batch of ${Int.toString(count)} observed actors without a party-size limit`,
    () => {
      let ids = Array.fromInitializer(
        ~length=count,
        index => hex(index + 1)->String.padStart(8, "0")->String.toUpperCase,
      )
      let encounter = compile([configured({"request": () => request(~ids, ())})], ())
      let samples = ids->Array.map(id => sample(3.0, ~id, ()))
      let run = continue(encounter, [result(3.0, 3.0, "2:0", positions(samples, ()))])
      partial(frame(run, 2).positionRequests, [{"actorIds": ids}])
      equal(run.session.contentFailures, [])
      equal(firstValues(run), {"outcome": "positions"})
    },
  )
)

test("accepts replies at authored deadlines and expires them one millisecond later", () => {
  Check.verify(
    Check.property(Check.integer({"min": 1.0, "max": 60_000.0}), timeoutMs => {
      let encounter = compile([configured({"request": () => request(~timeout=timeoutMs, ())})], ())
      let deadline = 2.0 +. timeoutMs
      let accepted = continue(encounter, [reply(3.0, deadline, deadline)])
      let expired = continue(encounter, [reply(3.0, deadline +. 1.0, deadline +. 1.0)])
      partial(frame(accepted, 2).positionRequests, [{"timeoutMs": timeoutMs}])
      equal(firstValues(accepted), {"outcome": "positions"})
      equal(firstValues(expired), {"outcome": "timeout"})
    }),
    {"numRuns": 50, "examples": [[1], [100], [15_000], [60_000]]},
  )
})

[0.0, -1.0, 0.5, infinity, nan, maximum]->Array.forEach(timeout =>
  test(`rejects an invalid query timeout of ${text(timeout)} without issuing a request`, () => {
    let encounter = compile([configured({"request": () => request(~timeout, ())})], ())
    let run = continue(encounter, [])
    equal(run.session.positionRequests, [])
    invalid(run)
  })
)

test("cannot consume a reply on the frame that first issues the request", () => {
  let encounter = compile([configured({"delayMs": 10})], ())
  let run = continue(encounter, [reply(3.0, 20.0, 20.0), reply(4.0, 21.0, 20.0)])
  equal(at(frame(run, 3).positionRequests, 0).requestId, "2:0")
  equal(frame(run, 3).alerts, [])
  equal(at(frame(run, 4).alerts, 0).values, {"outcome": "positions"})
})

test("delivers health from the same ordered snapshot as positions", () => {
  let resolve = ({query}: queryContext) =>
    {"outcome": query->health->Option.mapOr(raw("unknown"), value => raw(healthRatio(value)))}
  let encounter = compile([configured({"resolve": resolve})], ())
  let observed = sample(2.0, ~health={current: 0.0, maximum: 100.0}, ())
  let run = continue(encounter, [result(3.0, 3.0, "2:0", positions([observed], ()))])
  equal(firstValues(run), {"outcome": 0})
})

let validateResult = (run: Driver.driver, expected) => {
  let stale = expected == "stale"
  partial(run.session.alerts, stale ? [] : [{"values": {"outcome": expected}}])
  equal(run.session.ruleTrace->Array.some(trace => trace.reason == "stale"), stale)
  partial(run.session.logRuleTasks, stale ? [{"dueMs": 1002, "query": {"id": "2:0"}}] : [])
}

[
  ("missing heading", [Fields.Heading], sample(100.0, ()), 0.0, "unavailable"),
  ("zero heading", [Fields.Heading], sample(100.0, ~heading=0.0, ()), 0.0, "positions"),
  ("missing health", [Fields.Health], sample(100.0, ()), 0.0, "unavailable"),
  (
    "zero health",
    [Fields.Health],
    sample(100.0, ~health={current: 0.0, maximum: 100.0}, ()),
    0.0,
    "positions",
  ),
  ("before lower bound", [], sample(99.0, ()), 100.0, "stale"),
  ("on lower bound", [], sample(100.0, ()), 100.0, "positions"),
]->Array.forEach(((name, required, observed, lower, expected)) =>
  test("validates requested fields and sample bounds: " ++ name, () => {
    let encounter = compile([configured({"request": () => request(~required, ~lower, ())})], ())
    let run = continue(encounter, [result(3.0, 100.0, "2:0", positions([observed], ()))])
    validateResult(run, expected)
  })
)

let healthy = ({query}: queryContext) =>
  query->health->Option.mapOr(false, health => healthRatio(health) <= 0.85)
let watch = {"intervalMs": 100.0, "timeoutMs": 1000.0, "until": healthy}
let expires = ({lastQuery, nowMs}: expiryContext) =>
  {"alerts": [{"messageKey": "expired", "values": {"last": outcome(lastQuery), "at": nowMs}}]}
let expiry = {
  "intervalMs": 100.0,
  "timeoutMs": 1000.0,
  "until": healthy,
  "onExpire": expires,
}
let healthWatch = () => compile([configured({"watch": watch})], ())
let expiryWatch = () => compile([configured({"watch": expiry})], ~messages=expiryCatalog, ())
let territoryWatch = () =>
  compile(
    [configured({"scope": "territory", "watch": expiry})],
    ~messages=expiryCatalog,
    ~source=None,
    (),
  )
let healthSample = (at, current) =>
  positions([sample(at, ~health={current, maximum: 100.0}, ())], ())
let attemptId = attempt => "2:0:" ++ Int.toString(attempt)
let watchReply = (sequence, elapsedMs, attempt, current) =>
  result(sequence, elapsedMs, attemptId(attempt), healthSample(elapsedMs, current))
let expiredAt = (last, at) =>
  {"messageKey": "expired", "dueMs": at, "values": {"last": last, "at": at}}

test("issues retries with the original watch deadline", () => {
  let run = continue(healthWatch(), [watchReply(3.0, 850.0, 0, 90.0), tick(4.0, 950.0)])
  partial(
    frame(run, 4).positionRequests,
    [{"requestId": "2:0:1", "timeoutMs": 1000, "expiresAtMs": 1002}],
  )
})

[1002.0, 1200.0]->Array.forEach(at =>
  test("expires a territory watch without an encounter owner at " ++ text(at), () => {
    let run = continue(territoryWatch(), [tick(3.0, at)])
    equal(run.session.mechanicOwner, None)
    partial(run.session.alerts, [expiredAt("timeout", 1002.0)])
    equal(run.session.logRuleTasks, [])
  })
)

["reset", "sourceLost"]->Array.forEach(kind =>
  test("does not revive a cancelled territory watch after " ++ kind, () => {
    let run = continue(territoryWatch(), [ordered(kind, 3.0, 1200.0), tick(4.0, 1300.0)])
    equal(run.alerts, [])
    equal(run.session.logRuleTasks, [])
  })
)

[1002.0, 1200.0]->Array.forEach(at =>
  test("expires once at the total deadline, including sparse input at " ++ text(at), () => {
    let run = continue(
      expiryWatch(),
      [watchReply(3.0, 950.0, 0, 90.0), tick(4.0, 1001.0), tick(5.0, at), tick(6.0, at +. 1.0)],
    )
    equal(frame(run, 3).alerts, [])
    equal(frame(run, 4).alerts, [])
    partial(run.alerts, [expiredAt("positions", 1002.0)])
    equal(run.session.logRuleTasks, [])
    equal(run.failures, [])
  })
)

[("reply-first", "position"), ("tick-first", "expired")]->Array.forEach(((order, key)) =>
  test("honors input order at the watch deadline: " ++ order, () => {
    let run = continue(expiryWatch(), [])
    let request = run.request(None)
    if order == "tick-first" {
      run.tick(1002.0)->ignore
    }
    run.reply(1002.0, request, healthSample(1002.0, 80.0))->ignore
    run.tick(1002.0)->ignore
    partial(run.alerts, [{"messageKey": key, "dueMs": 1002}])
    equal(run.failures, [])
  })
)

[
  (watchReply(3.0, 1002.0, 0, 90.0), "positions"),
  (result(3.0, 1002.0, "2:0:0", UnavailableReply({})), "unavailable"),
  (tick(3.0, 1002.0), "timeout"),
]->Array.forEach(((input, last)) =>
  test(`passes the final ${last} result to expiry rather than success`, () => {
    let run = continue(expiryWatch(), [input])
    partial(run.session.alerts, [expiredAt(last, 1002.0)])
    equal(run.session.contentFailures, [])
  })
)

test("expires an unissued delayed watch without inventing a last query", () => {
  let encounter = compile(
    [configured({"watch": expiry, "delayMs": 200})],
    ~messages=expiryCatalog,
    (),
  )
  let run = continue(encounter, [tick(3.0, 1500.0)])
  partial(run.session.alerts, [expiredAt("none", 1202.0)])
  equal(run.session.positionRequests, [])
})

[0.0, 200.0]->Array.forEach(delayMs =>
  test(
    "orders expiry after intervening state changes on a sparse tick (delay " ++
    text(delayMs) ++ ")",
    () => {
      let match = {"code": "0038", "text": "query"}
      let observe = trigger(
        raw({
          "id": "watch",
          "eventKind": "gameLog",
          "match": match,
          "delayMs": delayMs,
          "request": () => request(~timeout=100.0, ()),
          "watch": {
            "intervalMs": 100,
            "timeoutMs": 1000,
            "until": () => false,
            "onExpire": ({state}: stageContext) =>
              {"alerts": [{"messageKey": "position", "values": {"outcome": state.stage}}]},
          },
        }),
      )
      let advance = trigger(
        raw({
          "id": "advance",
          "eventKind": "gameLog",
          "match": match,
          "delayMs": 500,
          "postRun": () => {"state": {"stage": 1}},
        }),
      )
      let encounter = compile(
        [observe, advance],
        ~id="ordered-expiry",
        ~initialize=raw((): stageState => {stage: 0}),
        (),
      )
      let run = continue(encounter, [tick(3.0, 1500.0)])
      partial(run.session.alerts, [{"dueMs": 1002.0 +. delayMs, "values": {"outcome": 1}}])
    },
  )
)

[
  ("phase closure", chat(3.0, 1002.0, "next")),
  ("reset", ordered("reset", 3.0, 1002.0)),
  ("source loss", ordered("sourceLost", 3.0, 1002.0)),
]->Array.forEach(((name, end)) =>
  test("cancels expiry when its owner closes at the deadline: " ++ name, () => {
    let run = continue(expiryWatch(), [end, tick(4.0, 1003.0)])
    equal(run.alerts, [])
    equal(run.session.logRuleTasks, [])
  })
)

test("reports an invalid expiry decision without running the success alert", () => {
  let behavior = merge(dict{}, expiry, {"onExpire": () => {"alerts": [{"messageKey": "missing"}]}})
  let encounter = compile([configured({"watch": behavior})], ~messages=expiryCatalog, ())
  let run = continue(encounter, [tick(3.0, 1002.0)])
  equal(run.session.alerts, [])
  invalid(run)
})

test("cancels the replaced watch's expiry and gives its replacement a new budget", () => {
  let rule = configured({
    "watch": expiry,
    "task": {"key": () => "watch", "policy": "replacePending"},
  })
  let encounter = compile([rule], ~messages=expiryCatalog, ())
  let run = continue(encounter, [chat(3.0, 502.0, "query"), tick(4.0, 1002.0), tick(5.0, 1502.0)])
  equal(frame(run, 4).alerts, [])
  partial(run.session.alerts, [{"messageKey": "expired", "dueMs": 1502, "values": {"at": 1502}}])
  equal(run.session.contentFailures, [])
})

test("waits for the HP threshold and ignores a late reply from the previous attempt", () => {
  let run = continue(healthWatch(), [])
  let first = run.request(None)
  run.reply(3.0, first, healthSample(3.0, 90.0))->ignore
  let retry = run.request(Some(run.tick(103.0)))
  equal(retry.requestId == first.requestId, false)
  let healthy = healthSample(104.0, 85.0)
  run.reply(104.0, first, healthy)->ignore
  equal(run.alerts, [])
  run.reply(105.0, retry, healthy)->ignore
  run.tick(205.0)->ignore
  partial(run.alerts, [{"messageKey": "position", "dueMs": 105}])
  equal(run.session.positionRequests, [])
  equal(run.failures, [])
})

[
  ("scope closure", chat(5.0, 104.0, "next"), watchReply(6.0, 105.0, 1, 80.0)),
  ("timeout", tick(5.0, 1002.0), watchReply(6.0, 1003.0, 1, 80.0)),
]->Array.forEach(((name, end, late)) =>
  test("ends a watch without an alert on " ++ name, () => {
    let run = continue(
      healthWatch(),
      [result(3.0, 3.0, "2:0:0", UnavailableReply({})), tick(4.0, 103.0), end, late],
    )
    equal(at(frame(run, 4).positionRequests, 0).requestId, "2:0:1")
    equal(run.alerts, [])
    equal(run.session.logRuleTasks, [])
  })
)

test("only satisfies a named watch with a fresh distance strictly below the threshold", () => {
  let distanceReply = (sequence, at, attempt, distance, sampledAtMs) =>
    result(sequence, at, attemptId(attempt), Distance({distance, sampledAtMs}))
  let rule = configured({
    "id": "watch-dummy",
    "request": () => {"targetName": "나무인형", "maxAgeMs": 100, "timeoutMs": 1000},
    "watch": {
      "intervalMs": 1000,
      "timeoutMs": 10_000,
      "until": ({query}: queryContext) =>
        query->Option.mapOr(false, reply =>
          switch reply {
          | Fields.Distance({distance}) => distance < 5.0
          | _ => false
          }
        ),
    },
  })
  let run = continue(
    compile([rule], ()),
    [
      distanceReply(3.0, 103.0, 0, 1.0, 2.0),
      tick(4.0, 1103.0),
      distanceReply(5.0, 1104.0, 1, 5.0, 1104.0),
      tick(6.0, 2104.0),
      distanceReply(7.0, 2105.0, 2, 4.9, 2105.0),
    ],
  )
  partial(frame(run, 2).positionRequests, [{"targetName": "나무인형", "requestId": "2:0:0"}])
  equal(run.alerts->Array.map(alert => alert.dueMs), [2105.0])
})

test("traces missing evidence and owner cancellation without retaining event payloads", () => {
  let run = continue(
    baseline(),
    [reply(3.0, 20.0, 2.0), chat(4.0, 21.0, "query"), chat(5.0, 22.0, "next")],
  )
  let cancelled = frame(run, 5).ruleTrace
  equal(
    at(frame(run, 3).ruleTrace, 0),
    {
      "ruleId": "ask-position",
      "ownerId": at(cancelled, 0).ownerId,
      "sequence": 2,
      "invocation": 0,
      "atMs": 20,
      "stage": "query",
      "reason": "stale",
    },
  )
  partial(
    cancelled,
    [
      {"sequence": 2, "atMs": 22, "stage": "cancel", "reason": "ownerClosed"},
      {"sequence": 4, "atMs": 22, "stage": "cancel", "reason": "ownerClosed"},
    ],
  )
})

test("rolls back nested fight state when any output in a batch is invalid", () => {
  let batch = trigger(
    raw({
      "id": "batch",
      "scope": "encounter",
      "eventKind": "gameLog",
      "match": {"code": "0038", "text": "query"},
      "postRun": () =>
        {
          "state": {"counts": {"completed": [1]}},
          "alerts": [
            raw({"id": "valid", "messageKey": "position", "values": {"outcome": "known"}}),
            raw({"id": "invalid", "messageKey": "position"}),
          ],
        },
    }),
  )
  let initialize = () => {"counts": {"completed": ([]: array<int>)}}
  let encounter = compile([batch], ~id="position-batch", ~initialize=raw(initialize), ())
  let run = continue(encounter, [])
  partial(
    run.session,
    {
      "sharedState": {"counts": {"completed": ([]: array<int>)}},
      "alertChanges": ([]: array<unit>),
      "contentFailures": [{"reason": "invalidResult"}],
    },
  )
})

[2001.0, 2501.0]->Array.forEach(at =>
  test("delivers a new loop scope's keyed cue before an equal-time task at " ++ text(at), () => {
    let cue = trigger(
      raw({
        "id": "cue",
        "on": {"kind": "timelineCue", "eventId": "active/main/loop/repeat/pulse"},
        "alert": {"messageKey": "cue", "outputId": "cue"},
      }),
    )
    let delayed = trigger(
      raw({
        "id": "delayed",
        "scope": "encounter",
        "eventKind": "gameLog",
        "match": {"code": "0038", "text": "query"},
        "delayMs": 1999,
        "alert": {"messageKey": "task"},
        "outputId": () => "task",
      }),
    )
    let source = `timeline 2 "Loop" {
    start "GameLog" code="0038" line="start"
    phase active {
        step main {
            enter "GameLog" code="0038" line="start"
            loop repeat start=1 every=3 count=2 {
                event pulse 1 name="Pulse"
            }
        }
    }
}
`
    let encounter = compile(
      [cue, delayed],
      ~id="cue-order",
      ~source=Some(source),
      ~messages="[messages]\ncue = \"Cue\"\ntask = \"Task\"",
      (),
    )
    let run = continue(encounter, [tick(3.0, at)])
    let keys = run.changes->Array.map(
      change =>
        switch change {
        | SessionFrame.Upsert({alert}) => alert.messageKey
        | Retract(_) => "retract"
        },
    )
    equal(keys, ["cue", "task"])
    equal(frame(run, 3).elapsedMs, at)
    let times = run.changes->Array.filterMap(
      change =>
        switch change {
        | SessionFrame.Upsert({alert}) => Some(alert.dueMs)
        | Retract(_) => None
        },
    )
    equal(times, [2001.0, 2001.0])
    run.upcoming()
    ->Vitest.expect
    ->contains({"id": "active/main/loop/repeat/pulse", "remainingMs": 5001.0 -. at})
  })
)

test("cancels pre-anchor evidence and requests on a wipe before the fight starts", () => {
  let source = `timeline 2 "Pre-anchor" {
    start "GameLog" code="0038" line="start"
    wipe "GameLog" code="0038" line="wipe"
}
`
  let encounter = compile([configured({"scope": "encounter"})], ~source=Some(source), ())
  let run = run(
    encounter,
    [at(opening, 0), chat(1.0, 1.0, "query"), chat(2.0, 2.0, "wipe"), chat(3.0, 3.0, "start")],
  )
  equal(frame(run, 1).positionRequests->Array.length, 1)
  equal(frame(run, 2).logRuleTasks, [])
  equal(frame(run, 3).mechanicOwner == frame(run, 1).mechanicOwner, false)
})

[true, false]->Array.forEach(sparse =>
  test(
    "applies cancellation before later deadlines when a phase closes, sparse input " ++
    text(sparse),
    () => {
      let rule = trigger(
        raw({
          "id": "cancel-next",
          "scope": "phase",
          "eventKind": "gameLog",
          "match": {"code": "0038", "text": ["a", "b"]},
          "delayMs": ({event}: eventContext) => event["text"] == "a" ? 10 : 20,
          "task": {"key": ({event}: eventContext) => event["text"]},
          "alert": alert,
          "resolve": ({event}: eventContext) => {"outcome": event["text"]},
          "postRun": ({event}: eventContext) =>
            event["text"] == "a" ? Some({"cancelTasks": ["b"]}) : None,
        }),
      )
      let encounter = compile([rule], ~id="sparse-post-run", ())
      let before = [at(opening, 0), at(opening, 1), chat(2.0, 2.0, "a"), chat(3.0, 2.0, "b")]
      let after = sparse ? [chat(4.0, 30.0, "next")] : [tick(4.0, 12.0), chat(5.0, 30.0, "next")]
      equal(outcomes(run(encounter, before->Array.concat(after)).alerts), ["a"])
    },
  )
)

let npc = (id, at) => sample(at, ~bnpcId=id, ())
[
  ("empty observation", [], Some(3.0), 3.0, "positions"),
  ("future empty observation", [], Some(4.0), 3.0, "stale"),
  ("old empty observation", [], Some(0.0), 11.0, "stale"),
  ("future table timestamp", [npc(17327.0, 3.0)], Some(4.0), 3.0, "stale"),
  ("matching NPC", [npc(17327.0, 3.0)], None, 3.0, "positions"),
  ("wrong NPC", [npc(17328.0, 3.0)], None, 3.0, "unavailable"),
  ("missing base NPC ID", [sample(3.0, ())], None, 3.0, "unavailable"),
  ("future NPC sample", [npc(17327.0, 4.0)], None, 3.0, "stale"),
]->Array.forEach(((name, samples, sampledAtMs, elapsedMs, expected)) =>
  test("validates discovered NPC samples: " ++ name, () => {
    let encounter = compile(
      [configured({"request": () => {"bnpcId": 17327, "maxAgeMs": 10, "timeoutMs": 1000}})],
      (),
    )
    let run = continue(
      encounter,
      [result(3.0, elapsedMs, "2:0", positions(samples, ~sampledAtMs?, ()))],
    )
    validateResult(run, expected)
  })
)

test("rejects an overflowing watch deadline before calling the request hook", () => {
  let calls = ref(0)
  let rule = configured({
    "request": () => {
      calls := calls.contents + 1
      request()
    },
    "watch": {"intervalMs": 100, "timeoutMs": maximum, "until": healthy},
  })
  let run = continue(compile([rule], ()), [])
  equal(calls.contents, 0)
  equal(run.session.positionRequests, [])
  invalid(run)
})

[1000.5, infinity, maximum +. 1.0]->Array.forEach(timeout =>
  test(`rejects invalid request timeout ${text(timeout)} before applying the watch limit`, () => {
    let rule = configured({"request": () => request(~timeout, ()), "watch": watch})
    let run = continue(compile([rule], ()), [])
    equal(run.session.positionRequests, [])
    invalid(run)
  })
)

test("caps the first request before adding a timeout that would overflow", () => {
  let rule = configured({"request": () => request(~timeout=maximum, ()), "watch": expiry})
  let run = continue(compile([rule], ~messages=expiryCatalog, ()), [tick(3.0, 1500.0)])
  partial(frame(run, 2).positionRequests, [{"requestId": "2:0:0", "expiresAtMs": 1002.0}])
  partial(run.alerts, [expiredAt("timeout", 1002.0)])
  equal(run.failures, [])
})

test("keeps the watch deadline when only the retry would overflow", () => {
  let rule = configured({"request": () => request(~timeout=maximum -. 2.0, ()), "watch": expiry})
  let run = continue(
    compile([rule], ~messages=expiryCatalog, ()),
    [watchReply(3.0, 850.0, 0, 90.0), tick(4.0, 950.0), tick(5.0, 1002.0)],
  )
  partial(frame(run, 4).positionRequests, [{"requestId": "2:0:1", "expiresAtMs": 1002.0}])
  partial(run.alerts, [expiredAt("timeout", 1002.0)])
  equal(run.failures, [])
})

test("caps a long retry interval at the original deadline without losing the last reply", () => {
  let behavior = merge(dict{}, expiry, {"intervalMs": maximum})
  let encounter = compile([configured({"watch": behavior})], ~messages=expiryCatalog, ())
  let run = continue(encounter, [watchReply(3.0, 950.0, 0, 90.0), tick(4.0, 1500.0)])
  equal(run.frames->Array.flatMap(frame => frame.positionRequests)->Array.length, 1)
  partial(run.alerts, [expiredAt("positions", 1002.0)])
  equal(run.failures, [])
})

[
  (false, true, ["guard", "request", "guard"]),
  (true, false, ["guard", "request", "guard", "until", "expire"]),
  (true, true, ["guard", "request", "guard", "until", "resolve", "postRun"]),
]->Array.forEach(((enabled, matched, expected)) =>
  test(
    `selects exactly one continuation at the deadline when enabled=${text(
        enabled,
      )} and matched=${text(matched)}`,
    () => {
      let calls = []
      let record = name => calls->Array.push(name)
      let rule = configured({
        "id": "watch-order",
        "guard": ({query}: queryContext) => {
          record("guard")
          query->Option.isNone || enabled
        },
        "request": () => {
          record("request")
          request()
        },
        "watch": {
          "intervalMs": 100,
          "timeoutMs": 1000,
          "until": () => {
            record("until")
            matched
          },
          "onExpire": () => {
            record("expire")
            dict{}
          },
        },
        "resolve": () => {
          record("resolve")
          {"outcome": "matched"}
        },
        "postRun": () => {
          record("postRun")
          dict{}
        },
      })
      let run = continue(compile([rule], ()), [watchReply(3.0, 1002.0, 0, 80.0), tick(4.0, 1002.0)])
      equal(run.failures, [])
      equal(calls, expected)
      equal(run.session.logRuleTasks, [])
    },
  )
)

test("keeps the replacement root's position query through late casts and stale replies", () => {
  let rule = configured({
    "scope": "encounter",
    "eventKind": "StartsUsing",
    "match": {"abilityId": "ABCD"},
  })
  let encounter = Compiler.compileEncounter(
    {
      id: "root-query",
      zoneId: One("123"),
      rootActor: raw(HuntCasts.identifyCaster),
      triggers: [rule],
    },
    None,
    {en: catalog, ko: catalog},
  ).encounter
  let cast = (sequence, at, actor) =>
    log(sequence, at, `StartsCasting 14:${actor}:Boss:ABCD:Attack:E0000000::1.5:0:0:0:0`)
  let replay = run(
    encounter,
    [
      log(1.0, 0.0, "Territory 01:123:Query"),
      cast(2.0, 100.0, "40000001"),
      log(3.0, 200.0, "Death 19:40000001:Boss:10FF0001:Player"),
      cast(4.0, 300.0, "40000002"),
      cast(5.0, 400.0, "40000001"),
      reply(6.0, 500.0, 500.0),
      result(7.0, 1300.0, "4:0", positions([sample(1300.0, ())], ())),
      tick(8.0, 1300.0),
    ],
  )
  equal(frame(replay, 2).logRuleTasks, [])
  equal(frame(replay, 4).positionRequests, [])
  equal(frame(replay, 5).alerts, [])
  equal(outcomes(replay.alerts), [Some("positions")])
  equal(replay.session.logRuleTasks, [])
})

[200.0, 1002.0, 1200.0]->Array.forEach(at =>
  test("closes the previous territory watch on same-zone entry at " ++ text(at), () => {
    let run = continue(
      territoryWatch(),
      [log(3.0, at, "Territory 01:123:New instance"), tick(4.0, 1300.0)],
    )
    equal(run.alerts, [])
    equal(run.session.logRuleTasks, [])
  })
)

let scheduled = Some(`timeline 2 "Scheduled" {
  start GameLog code="0038" line="start"
  phase fight {
    step first { enter GameLog code="0038" line="start"; }
    step second { after 1 from="fight/first"; event hit 1 name=Hit; }
  }
}`)

[true, false]->Array.forEach(sparse => {
  // First starts at 1 ms and closes at 1001 ms. The query row arrives at 2 ms.
  let inputs = sparse
    ? [tick(3.0, 1200.0)]
    : [tick(3.0, 1000.0), tick(4.0, 1001.0), tick(5.0, 1200.0)]
  test("keeps only phase alarms due before scheduled closure, sparse " ++ text(sparse), () => {
    let alarm = (id, delayMs, scope) =>
      trigger(
        raw({
          "id": id,
          "scope": scope,
          "eventKind": "gameLog",
          "match": {"code": "0038", "text": "query"},
          "delayMs": delayMs,
          "alert": alert,
          "resolve": () => {"outcome": id},
        }),
      )
    let encounter = compile(
      [
        alarm("before", 998, "phase"),
        alarm("at", 999, "phase"),
        alarm("after", 1000, "phase"),
        alarm("survivor", 1001, "encounter"),
      ],
      ~source=scheduled,
      (),
    )
    let result = continue(encounter, inputs)
    let entry: EncounterRouter.route = {id: "scheduled", encounter: raw(encounter)}
    let routed = Replay.runRouted([entry], sourceId, opening->Array.concat(inputs), None)
    let routedAlerts = routed.frames->Array.flatMap(frame => frame.state.session.alerts)
    equal(outcomes(routedAlerts), ["before", "survivor"])
    equal(outcomes(result.alerts), ["before", "survivor"])
    equal(result.session.logRuleTasks, [])
  })
  test("cancels phase query timeouts at scheduled closure, sparse " ++ text(sparse), () => {
    let encounter = compile([trigger(raw(queryRule))], ~source=scheduled, ())
    let result = continue(encounter, inputs)
    equal(frame(result, 2).positionRequests->Array.length, 1)
    equal(result.alerts, [])
    equal(result.session.logRuleTasks, [])
  })
  test("drops phase watch retries crossing scheduled closure, sparse " ++ text(sparse), () => {
    let encounter = compile(
      [configured({"watch": expiry})],
      ~source=scheduled,
      ~messages=expiryCatalog,
      (),
    )
    let result = continue(
      encounter,
      [watchReply(3.0, 850.0, 0, 90.0), tick(4.0, 950.0)]->Array.concat(
        sparse ? [tick(5.0, 1200.0)] : [tick(5.0, 1001.0), tick(6.0, 1200.0)],
      ),
    )
    partial(frame(result, 4).positionRequests, [{"requestId": "2:0:1"}])
    partial(
      frame(result, 5).ruleTrace,
      [{"stage": "cancel", "reason": "ownerClosed", "atMs": 1001}],
    )
    equal(result.alerts, [])
    equal(result.session.logRuleTasks, [])
  })
})
