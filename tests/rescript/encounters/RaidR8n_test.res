open EncounterTimelineScenario
let entry = registration("dt-raid-r8n")
let registration = entry
let player: Input.actor = {id: "10FF0001", name: "Player"}
let driver = (~job=24.0, ~language="en", ()) => {
  let run = createDriver(registration, "r8n", Some(language), None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4EE"}))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": job,
    }),
  )->ignore
  run
}
let boss: Input.actor = {id: "40000001", name: "Howling Blade"}
[("en", "Howling Blade", "Spread"), ("ko", "하울링 블레이드", "산개")]->Array.forEach(((
  language,
  name,
  text,
)) =>
  checkAsync(
    "r8n",
    `retains personal Gust guidance after Tactical Pack recovery in ${language}`,
    async () => {
      let run = driver(~job=24.0, ~language, ())
      run.log(1000.0, Input.action("A37C", {...boss, name}, None))->ignore
      equal(remaining(run, "/untargetable-1601"), Some(4100.0))
      partial(
        run.log(
          2000.0,
          `TargetIcon 1B:${Driver.text(player.id)}:Player:0000:0000:0178:0000:0000:0000`,
        ).alerts,
        [
          {
            "messageKey": "global.spread",
            "speechKey": "global.spread",
            "dueMs": 2000.0,
            "severity": "info",
            "durationMs": 3000.0,
          },
        ],
      )
      let locale = await ContentRuntime.createI18n(language, entry.catalogs)
      equal(translated(locale, "global.spread", None), Some(text))
      run.log(2100.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
      equal(run.upcoming(), [])
      equal(run.failures, [])
    },
  )
)

[("en", "Howling Blade", "In N"), ("ko", "하울링 블레이드", "북 안")]->Array.forEach(((
  language,
  name,
  text,
)) =>
  checkAsync(
    "r8n",
    `retains landing guidance after Ravenous Saber recovery in ${language}`,
    async () => {
      let run = driver(~job=24.0, ~language, ())
      let source: Input.actor = {...boss, name}
      run.log(1000.0, Input.cast("A743", source, None, None))->ignore
      equal(remaining(run, "/ravenous-saber-1-2568"), Some(3400.0))
      partial(
        run.log(2000.0, Input.cast("A910", source, None, None)).alerts,
        [{"messageKey": "inLater", "dueMs": 2000.0, "severity": "info"}],
      )
      run.log(4000.0, "271 10F:40000001:0:00:00:100:85:0")->ignore
      equal(run.tick(4699.0).alerts, [])
      let frame = run.tick(4700.0)
      partial(
        frame.alerts,
        [
          {
            "messageKey": "inDirection",
            "speechKey": "inDirection",
            "dueMs": 4700.0,
            "durationMs": 3000.0,
            "severity": "info",
            "values": {"dir": "N"},
          },
        ],
      )
      equal(frame.positionRequests, [])
      let locale = await ContentRuntime.createI18n(language, entry.catalogs)
      equal(
        translatedMessage(
          locale,
          "inDirection",
          Some({values: ?alertValues(frame.alerts->Array.get(0))}),
        ),
        Some(text),
      )
      run.log(4800.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
      equal(run.upcoming(), [])
      equal(run.failures, [])
    },
  )
)

["Howling Blade", "하울링 블레이드"]->Array.forEach(name =>
  check("r8n", `cancels Moonlight acquisition immediately on the next start from ${name}`, () => {
    let run = driver()
    run.log(100.0, Input.cast("A97B", {...boss, name}, None, None))->ignore
    let shadow: Input.actor = {id: "40000010", name: "Moonlit Shadow"}
    let impact = index =>
      Input.action(
        "A97E",
        shadow,
        Some({actionSequence: "AA", targetIndex: index, targetCount: 2.0}),
      )
    run.log(200.0, impact(1.0))->ignore
    run.log(210.0, impact(0.0))->ignore
    partial(run.session.sharedState, {"received": 1.0})
    let request = run.request(Some(run.tick(300.0)))
    run.log(350.0, Input.cast("A375", {id: "40000002", name: "Other"}, None, None))->ignore
    equal(run.session.logRuleTasks->Array.length, 1)
    run.log(400.0, Input.cast("A375", {...boss, name}, None, None))->ignore
    equal(run.session.logRuleTasks, [])
    partial(
      run.session.ruleTrace,
      [
        Replay.raw({"ruleId": "moonlight-reset", "stage": "resolve", "reason": "committed"}),
        Replay.raw({"stage": "cancel", "reason": "trigger"}),
      ],
    )
    run.reply(
      450.0,
      request,
      PositionQuery.Positions({
        positions: [{actorId: "40000010", sampledAtMs: 440.0, x: 100.0, y: 85.0}],
      }),
    )->ignore
    equal(
      run.session.sharedState,
      {"moonlightOrderKnown": true, "received": 0.0, "cleaves": Dict.make(), "dash": 0.0},
    )
    run.log(500.0, "271 10F:40000011:0:00:00:100:85:0")->ignore
    run.log(510.0, Input.action("A97E", {id: "40000011", name: "Moonlit Shadow"}, None))->ignore
    run.tick(610.0)->ignore
    equal(
      run.session.sharedState,
      {"moonlightOrderKnown": true, "received": 1.0, "cleaves": {"1": "W"}, "dash": 0.0},
    )
    equal(run.alerts, [])
    equal(run.failures, [])
  })
)

check(
  "r8n",
  "cancels a Moonlight move at its deadline without resolving against the new mechanic",
  () => {
    let run = driver()
    let shadow: Input.actor = {id: "40000010", name: "Moonlit Shadow"}
    run.log(100.0, Input.cast("A97B", boss, None, None))->ignore
    run.log(200.0, Input.cast("A97C", shadow, None, None))->ignore
    run.log(210.0, Input.cast("A97D", shadow, None, None))->ignore
    equal(run.session.logRuleTasks->Array.length, 1)
    run.log(1710.0, Input.cast("A375", boss, None, None))->ignore
    equal(run.session.logRuleTasks, [])
    partial(
      run.session.ruleTrace,
      [
        Replay.raw({"ruleId": "moonlight-reset", "stage": "resolve", "reason": "committed"}),
        Replay.raw({"ruleId": "moonlight-move", "stage": "cancel", "reason": "trigger"}),
      ],
    )
    run.tick(1800.0)->ignore
    equal(run.alerts, [])
    equal(run.failures, [])
  },
)

check("r8n", "rejects a landing reply that violates its required heading contract", () => {
  let run = driver()
  run.log(100.0, Input.cast("A96D", boss, None, None))->ignore
  let request = run.request(Some(run.tick(2800.0)))
  run.reply(
    2850.0,
    request,
    PositionQuery.Positions({
      positions: [{actorId: boss.id, sampledAtMs: 2840.0, x: 100.0, y: 85.0}],
    }),
  )->ignore
  equal(run.session.alerts, [])
  partial(
    run.session.ruleTrace,
    [
      Replay.raw({"stage": "query", "reason": "unavailable"}),
      Replay.raw({"stage": "resolve", "reason": "position.unobserved"}),
    ],
  )
  equal(run.session.logRuleTasks, [])
})

check("r8n", "requests landing heading at cast end plus 1.2 seconds and uses the reply", () => {
  let run = driver()
  run.log(50.0, "271 10F:40000001:0:00:00:100:100:0")->ignore
  partial(
    run.log(100.0, Input.cast("A96D", boss, None, None)).alerts,
    [{"messageKey": "inLater", "dueMs": 100.0}],
  )
  equal(run.tick(2799.0).positionRequests, [])
  let request = EncounterScenario.at(run.tick(2800.0).positionRequests, 0)
  partial(request, {"actorIds": [boss.id], "required": ["heading"], "notBeforeMs": 1600.0})
  let resolved = run.next(
    Driver.wire({
      "kind": "positionQueryResult",
      "elapsedMs": 2850.0,
      "requestId": request.requestId,
      "result": {
        "kind": "positions",
        "positions": [
          {"actorId": boss.id, "sampledAtMs": 2840.0, "x": 100.0, "y": 85.0, "heading": 0.0},
        ],
      },
    }),
  )
  partial(resolved.alerts, [{"messageKey": "inDirection", "values": {"dir": "N"}}])
})

check("r8n", "combines four clone positions in receipt order and resets the next Moonlight", () => {
  let run = driver()
  run.log(100.0, Input.cast("A97B", boss, None, None))->ignore
  let setup = [
    ("40000010", "A97E", 100.0, 85.0),
    ("40000011", "A97F", 115.0, 100.0),
    ("40000012", "A97E", 115.0, 100.0),
    ("40000013", "A97F", 100.0, 115.0),
  ]
  setup->Array.forEachWithIndex(((id, _, x, y), ordinal) => {
    let index = Int.toFloat(ordinal)
    run.log(
      200.0 +. index,
      `271 10F:${Driver.text(id)}:0:00:00:${Driver.text(x)}:${Driver.text(y)}:0`,
    )->ignore
  })
  setup->Array.forEachWithIndex(((id, ability, _, _), ordinal) => {
    let index = Int.toFloat(ordinal)
    run.log(300.0 +. index, Input.action(ability, {id, name: "Moonlit Shadow"}, None))->ignore
  })
  partial(run.tick(401.0).alerts, [{"messageKey": "quadrant", "values": {"dir": "NE"}}])
  partial(
    run.tick(403.0).alerts,
    [{"messageKey": "quadrants", "values": {"first": "NE", "second": "SE"}}],
  )
  let shadow: Input.actor = {id: "40000010", name: "Moonlit Shadow"}
  run.log(500.0, Input.cast("A97C", shadow, None, None))->ignore
  run.log(510.0, Input.cast("A97D", shadow, None, None))->ignore
  equal(run.tick(2009.0).alerts, [])
  partial(
    run.tick(2010.0).alerts,
    [{"messageKey": "quadrant", "dueMs": 2010.0, "values": {"dir": "SE"}}],
  )
  run.log(2100.0, Input.cast("A375", boss, None, None))->ignore
  partial(run.session.sharedState, {"received": 0.0, "cleaves": Dict.make(), "dash": 0.0})
})

check("r8n", "does not mistake a cut-start clone pair for the opening pair", () => {
  let run = driver()
  run.log(100.0, "271 10F:40000010:0:00:00:100:85:0")->ignore
  run.log(110.0, "271 10F:40000011:0:00:00:115:100:0")->ignore
  run.log(200.0, Input.action("A97E", {id: "40000010", name: "Moonlit Shadow"}, None))->ignore
  run.log(210.0, Input.action("A97F", {id: "40000011", name: "Moonlit Shadow"}, None))->ignore
  equal(run.tick(310.0).alerts, [])
  equal(run.session.positionRequests, [])
  run.log(400.0, Input.cast("A375", boss, None, None))->ignore
  run.log(500.0, Input.action("A97E", {id: "40000010", name: "Moonlit Shadow"}, None))->ignore
  run.log(510.0, Input.action("A97F", {id: "40000011", name: "Moonlit Shadow"}, None))->ignore
  partial(
    run.tick(610.0).alerts,
    [{"messageKey": "quadrant", "values": {"dir": "NE"}, "dueMs": 610.0}],
  )
})

[true, false]->Array.forEach(observedPull =>
  check(
    "r8n",
    `distinguishes an observed pull from an initial combat snapshot: ${Driver.text(observedPull)}`,
    () => {
      let run = driver()
      if observedPull {
        run.log(0.0, "260 104:1:0:1:1")->ignore
      }
      run.log(10.0, "260 104:1:1:1:1")->ignore
      run.log(100.0, "271 10F:40000010:0:00:00:100:85:0")->ignore
      run.log(110.0, "271 10F:40000011:0:00:00:115:100:0")->ignore
      run.log(200.0, Input.action("A97E", {id: "40000010", name: "Moonlit Shadow"}, None))->ignore
      run.log(210.0, Input.action("A97F", {id: "40000011", name: "Moonlit Shadow"}, None))->ignore
      let alerts = run.tick(310.0).alerts
      equal(
        alerts->Array.map(
          alert =>
            {
              "messageKey": alert.SessionFrame.messageKey,
              "dueMs": alert.dueMs,
              "values": renderValues(alert),
            },
        ),
        observedPull ? [{"messageKey": "quadrant", "dueMs": 310.0, "values": {"dir": "NE"}}] : [],
      )
    },
  )
)

check("r8n", "forgets Moonlight progress on wipe without querying an unknown round", () => {
  let run = driver()
  run.log(0.0, "260 104:1:0:1:1")->ignore
  run.log(10.0, "260 104:1:1:1:1")->ignore
  run.log(100.0, Input.cast("A97B", boss, None, None))->ignore
  run.log(200.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
  run.log(300.0, Input.action("A97E", {id: "40000010", name: "Moonlit Shadow"}, None))->ignore
  let frame = run.tick(400.0)
  equal(frame.alerts, [])
  equal(frame.positionRequests, [])
  equal(
    run.session.sharedState,
    {"moonlightOrderKnown": false, "received": 0.0, "cleaves": Dict.make(), "dash": 0.0},
  )
  equal(run.failures, [])
})

check("r8n", "keeps Moonlight receipt order when position replies arrive in reverse order", () => {
  let run = driver()
  run.log(100.0, Input.cast("A97B", boss, None, None))->ignore
  run.log(200.0, Input.action("A97E", {id: "40000010", name: "Moonlit Shadow"}, None))->ignore
  run.log(210.0, Input.action("A97F", {id: "40000011", name: "Moonlit Shadow"}, None))->ignore
  let first = run.request(Some(run.tick(300.0)))
  let second = run.request(Some(run.tick(310.0)))
  equal(
    run.reply(
      320.0,
      second,
      PositionQuery.Positions({
        positions: [{actorId: "40000011", sampledAtMs: 315.0, x: 115.0, y: 100.0}],
      }),
    ).alerts,
    [],
  )
  partial(
    run.reply(
      330.0,
      first,
      PositionQuery.Positions({
        positions: [{actorId: "40000010", sampledAtMs: 325.0, x: 100.0, y: 85.0}],
      }),
    ).alerts,
    [{"messageKey": "quadrant", "dueMs": 330.0, "durationMs": 10000.0, "values": {"dir": "NE"}}],
  )
  partial(run.session.sharedState, {"cleaves": {"1": "W", "2": "S"}})
  equal(run.failures, [])
})
