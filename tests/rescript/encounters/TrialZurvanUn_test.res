open EncounterTimelineScenario
let boss: Input.actor = {id: "40000001", name: "Zurvan"}
let wile: Input.actor = {id: "40000002", name: "Execrated Wile"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let another: Input.actor = {id: "10000003", name: "Another"}
let registered = () => {
  let registration = registration("ew-trial-zurvan-un")

  registration
}
let driver = (~job=JobIds.jobIds.drg->Int.toFloat, ()) => {
  let run = createDriver(registered(), "zurvan-un", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "485")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": job,
    }),
  )->ignore
  run.log(0.0, "260 104:0:0:1:0")->ignore
  run
}
let marker = (id, target: Input.actor) => {
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:0000:0000:0000`
}
check(
  "zurvan-un",
  "only warns once per Ice and Fire execution even when target batches interleave",
  () => {
    let run = driver()
    partial(
      run.log(1000.0, Input.action("8561", boss, Some({actionSequence: "A1"}))).alerts,
      [{"messageKey": "outsideHitbox"}],
    )
    partial(
      run.log(2000.0, Input.action("8561", boss, Some({actionSequence: "A2"}))).alerts,
      [{"messageKey": "outsideHitbox"}],
    )
    let trailing = Input.action(
      "8561",
      boss,
      Some({actionSequence: "0000a1", targetIndex: 1.0, targetCount: 2.0}),
    )
    equal(run.log(2001.0, trailing).alerts, [])
  },
)

let tether = (id, source: Input.actor, target: Input.actor) => {
  `Tether 23:${Driver.text(source.id)}:${Driver.text(source.name)}:${Driver.text(
      target.id,
    )}:${Driver.text(target.name)}:0000:0000:${id}:0:0:0`
}
let forecast = (run: Driver.driver) => {
  let document =
    timelineFrame(run.session)->Option.getOrThrow->(frame => frame.TimelineState.document)
  let events = TimelinePlan.byId(document)
  run.upcoming()->Array.map(({id, remainingMs}) => (
    events->Map.get(id)->Option.map(event => event.TimelineScopes.name)->Option.getOr(""),
    remainingMs,
  ))
}
let expectWarningText = async (alert: SessionFrame.alert, text) => {
  let translator = await ContentRuntime.createI18n("en", registered().catalogs)
  [Some(alert.messageKey), alert.speechKey]->Array.forEach(key => {
    equal(
      translatedMessage(
        translator,
        key->Option.getOr(""),
        Some({language: "en", values: ?renderValues(alert)}),
      ),
      Some(text["en"]),
    )
    equal(
      translatedMessage(
        translator,
        key->Option.getOr(""),
        Some({language: "ko", values: ?renderValues(alert)}),
      ),
      Some(text["ko"]),
    )
  })
}
[
  ("Biting Halberd", Input.cast("8562", boss, None, None), "global.getBehind", "alert"),
  ("Tail End", Input.cast("8563", boss, None, None), "global.getOut", "alert"),
  ("Ciclicle", Input.cast("8564", boss, None, None), "global.getIn", "alert"),
  ("Meracydian Fear", Input.cast("856F", wile, None, None), "global.lookAwayFrom", "alert"),
  (
    "Tyrfing on the player",
    Input.cast("8576", boss, Some(player), None),
    "global.tankCleaveOnYou",
    "info",
  ),
  ("Flaming Halberd on the player", marker("002C", player), "global.spread", "info"),
]->Array.forEach(((_label, line, messageKey, severity)) =>
  check("zurvan-un", `preserves the ${_label} warning`, () => {
    partial(
      driver().log(100.0, line).alerts,
      [{"messageKey": messageKey, "severity": severity, "dueMs": 100.0}],
    )
  })
)

check(
  "zurvan-un",
  "warns for Metal Cutter four seconds early and keeps both source suppression periods",
  () => {
    let run = driver(~job=JobIds.jobIds.pld->Int.toFloat, ())
    run.log(100.0, "260 104:0:1:0:1")->ignore
    equal(at(forecast(run), 0), ("Metal Cutter", 6400.0))
    partial(
      [run.tick(2499.0).alerts, run.tick(2500.0).alerts],
      [[], [{"severity": "info", "dueMs": 2500.0, "values": {"cue": "tankCleave"}}]],
    )
    equal(run.tick(6600.0).alerts, [])
    partial(run.tick(18000.0).alerts, [{"severity": "info", "dueMs": 18000.0}])
    run.log(40700.0, Input.action("8559", boss, None))->ignore
    partial(run.tick(57800.0).alerts, [{"severity": "info", "dueMs": 57800.0}])
    run.log(61800.0, Input.action("8579", boss, None))->ignore
    equal(run.tick(62900.0).alerts, [])
    partial(run.tick(76100.0).alerts, [{"severity": "info", "dueMs": 76100.0}])
    equal([run.tick(81200.0).alerts, run.tick(91400.0).alerts], [[], []])
  },
)

check("zurvan-un", "restarts the post-drop clock on each observed Metal Cutter repeat", () => {
  let run = driver()
  run.log(100.0, "260 104:0:1:0:1")->ignore
  run.log(40700.0, Input.action("8559", boss, None))->ignore
  run.log(61800.0, Input.action("8579", boss, None))->ignore
  run.log(108600.0, Input.action("8579", boss, None))->ignore
  contains(forecast(run), ("Metal Cutter", 5100.0))
  contains(forecast(run), ("Wave Cannon (avoid)", 22400.0))
  run.log(137100.0, Input.action("8579", boss, None))->ignore
  contains(forecast(run), ("Wave Cannon (avoid)", 22400.0))
})

[
  {"elapsedMs": 113099.0, "repeats": false},
  {"elapsedMs": 113100.0, "repeats": true},
  {"elapsedMs": 139800.0, "repeats": true},
]->Array.forEach(sample => {
  let elapsedMs = sample["elapsedMs"]
  let repeats = sample["repeats"]
  check(
    "zurvan-un",
    `keeps the earlier Soar sync until its window ends (${Driver.text(elapsedMs)} ms)`,
    () => {
      let run = driver()
      run.log(100.0, "260 104:0:1:0:1")->ignore
      run.log(100000.0, Input.action("855A", boss, None))->ignore
      contains(forecast(run), ("Metal Cutter", 6100.0))
      run.log(121300.0, Input.action("857E", boss, None))->ignore
      contains(forecast(run), ("Flaming Halberd", 9100.0))
      if elapsedMs == 139800.0 {
        run.log(183100.0, Input.action("857E", boss, None))->ignore
      }
      let soaringAt = 100000.0 +. elapsedMs
      run.log(soaringAt, Input.action("857E", boss, None))->ignore
      contains(forecast(run), ("Demonic Dive", 14200.0))
      run.tick(soaringAt +. 21000.0)->ignore
      equal(at(forecast(run), 0), repeats ? ("Metal Cutter", 4400.0) : ("The Demon's Claw", 7400.0))
      equal(run.failures, [])
    },
  )
})

check(
  "zurvan-un",
  "follows the second Eidos, Biting Halberd repeat, adds, and final reentry",
  () => {
    let run = driver()
    run.log(100.0, "260 104:0:1:0:1")->ignore
    run.log(100000.0, Input.action("855A", boss, None))->ignore
    run.log(160000.0, Input.action("8560", boss, None))->ignore
    contains(forecast(run), ("Ice and Fire", 3100.0))
    run.log(163100.0, Input.action("8561", boss, None))->ignore
    run.log(225100.0, Input.action("8562", boss, None))->ignore
    contains(forecast(run), ("Southern Cross (snapshot)", 6100.0))
    run.log(235000.0, Input.action("8567", boss, None))->ignore
    equal(at(forecast(run), 0), ("Eidos", 490300.0))
    run.log(270000.0, Input.action("8568", boss, None))->ignore
    contains(forecast(run), ("Ahura Mazda", 9700.0))
    run.log(279700.0, Input.action("8569", boss, None))->ignore
    contains(forecast(run), ("--targetable--", 18200.0))
    contains(forecast(run), ("Infinite Fire/Infinite Ice", 24400.0))
    run.log(600000.0, Input.cast("8592", boss, None, None))->ignore
    contains(forecast(run), ("Flame Halberd Enrage", 9100.0))
  },
)

check(
  "zurvan-un",
  "recovers a cold final clock from Ahura Mazda while a recurring Tyrfing leaves it waiting",
  () => {
    let run = driver()
    run.log(100.0, Input.action("8576", boss, None))->ignore
    equal(forecast(run), [])
    run.log(200.0, Input.action("8569", boss, Some({targetIndex: 1.0, targetCount: 8.0})))->ignore
    contains(forecast(run), ("--targetable--", 18200.0))
    contains(forecast(run), ("Infinite Fire/Infinite Ice", 24400.0))
  },
)

[
  {"target": player, "severity": "alarm", "en": "Wave Cannon on YOU", "ko": "파동포 대상자"},
  {
    "target": other,
    "severity": "alert",
    "en": "Away from Other -- Wave Cannon",
    "ko": "Other 피하기 -- 파동포",
  },
]->Array.forEach(sample =>
  checkAsync(
    "zurvan-un",
    `distinguishes Wave Cannon's own and other targeting (${sample["target"].name})`,
    async () => {
      let {alerts} = driver().log(100.0, marker("000E", sample["target"]))
      partial(alerts, [{"severity": sample["severity"], "dueMs": 100.0}])
      await expectWarningText(at(alerts, 0), {"en": sample["en"], "ko": sample["ko"]})
    },
  )
)

check("zurvan-un", "a repeated Wave Cannon row cannot clear the next Demon’s Claw", () => {
  let run = driver()
  let hit = Input.action(
    "857B",
    boss,
    Some({actionSequence: "A1", targetIndex: 1.0, targetCount: 8.0}),
  )
  run.log(10000.0, hit)->ignore
  run.log(56800.0, Input.cast("857A", boss, Some(other), None))->ignore
  run.log(56900.0, hit)->ignore
  partial(
    run.log(63900.0, Input.cast("857B", boss, Some(boss), None)).alerts,
    [{"messageKey": "global.stackOnPlayer", "values": {"player": other.name}}],
  )
})

check(
  "zurvan-un",
  "stacks on the last Demon's Claw target unless the player is stunned in the stack",
  () => {
    let run = driver()
    run.log(100.0, Input.cast("857A", boss, Some(other), None))->ignore
    partial(
      run.log(7200.0, Input.cast("857B", boss, Some(boss), None)).alerts,
      [
        {
          "messageKey": "global.stackOnPlayer",
          "values": {"player": other.name},
          "severity": "alert",
        },
      ],
    )
    run.log(10000.0, Input.action("857B", boss, None))->ignore
    run.log(56800.0, Input.cast("857A", boss, Some(player), None))->ignore
    equal(run.log(63900.0, Input.cast("857B", boss, Some(boss), None)).alerts, [])
    run.log(67000.0, Input.action("857B", boss, Some({targetIndex: 1.0, targetCount: 8.0})))->ignore
    partial(
      run.log(125700.0, Input.cast("857B", boss, Some(boss), None)).alerts,
      [{"messageKey": "global.stackMarker", "severity": "alert"}],
    )
  },
)

[
  {"seen": "cast", "atMs": 7200.0, "input": Input.cast("857B", boss, Some(boss), None)},
  {
    "seen": "impact",
    "atMs": 10000.0,
    "input": Input.action("857B", boss, Some({targetIndex: 1.0, targetCount: 8.0})),
  },
]->Array.forEach(sample => {
  let atMs = sample["atMs"]
  let input = sample["input"]
  let seen = sample["seen"]
  check(
    "zurvan-un",
    `clears the Wave Cannon target when only its ${Driver.text(seen)} is observed`,
    () => {
      let run = driver()
      run.log(100.0, Input.cast("857A", boss, Some(player), None))->ignore
      equal(run.log(atMs, input).alerts, [])
      partial(
        run.log(63900.0, Input.cast("857B", boss, Some(boss), None)).alerts,
        [{"messageKey": "global.stackMarker", "severity": "alert"}],
      )
    },
  )
})

[
  {"observedImpact": true, "flameAtMs": 600.0},
  {"observedImpact": false, "flameAtMs": 1100.0},
]->Array.forEach(sample => {
  let observedImpact = sample["observedImpact"]
  let flameAtMs = sample["flameAtMs"]
  check(
    "zurvan-un",
    `uses Cool Flame only for its Demonic Dive (impact observed: ${Driver.text(observedImpact)})`,
    () => {
      let run = driver()
      run.log(100.0, marker("003E", other))->ignore
      run.log(flameAtMs, marker("0017", player))->ignore
      equal(run.tick(1100.0).alerts, [])
      run.log(2000.0, Input.action("855E", boss, None))->ignore
      if observedImpact {
        run.log(2900.0, Input.action("855F", boss, None))->ignore
      }
      run.log(61900.0, marker("003E", player))->ignore
      run.log(62400.0, marker("0017", other))->ignore
      equal(run.tick(62899.0).alerts, [])
      partial(
        run.tick(62900.0).alerts,
        [{"messageKey": "global.stackOnYou", "severity": "alert", "dueMs": 62900.0}],
      )
    },
  )
})

check("zurvan-un", "keeps the Cool Flame veto for duplicate Demonic Dive marker rows", () => {
  let run = driver()
  run.log(100.0, marker("0017", player))->ignore
  run.log(200.0, marker("003E", other))->ignore
  run.log(400.0, marker("003E", other))->ignore
  equal(run.tick(1200.0).alerts, [])
  equal(run.tick(1400.0).alerts, [])
})

checkAsync(
  "zurvan-un",
  "rebuilds Broken Seal assignments after each resolution and delays the color cue two seconds",
  async () => {
    let run = driver()
    let linkedFire = run.log(100.0, tether("0005", other, player)).alerts
    partial(linkedFire, [{"severity": "alert", "dueMs": 100.0}])
    await expectWarningText(
      at(linkedFire, 0),
      {"en": "Tethered with Other", "ko": "선 연결 Other"},
    )
    run.log(200.0, Input.gain("477", boss, player, Some("00"), Some(60.0)))->ignore
    equal(run.tick(2199.0).alerts, [])
    let fire = run.tick(2200.0).alerts
    partial(fire, [{"severity": "info", "dueMs": 2200.0}])
    await expectWarningText(at(fire, 0), {"en": "Fire on you", "ko": "불"})
    let firstSeal = run.log(41000.0, Input.cast("857D", boss, None, None)).alerts
    partial(firstSeal, [{"severity": "alert"}])
    await expectWarningText(
      at(firstSeal, 0),
      {"en": "Fire towers with Other", "ko": "불 기둥 +Other"},
    )
    run.log(45100.0, Input.action("857D", boss, Some({targetIndex: 2.0, targetCount: 8.0})))->ignore
    let linkedIce = run.log(66900.0, tether("0008", player, another)).alerts
    await expectWarningText(
      at(linkedIce, 0),
      {"en": "Tethered with Another", "ko": "선 연결 Another"},
    )
    run.log(67000.0, Input.gain("478", boss, player, Some("00"), Some(60.0)))->ignore
    let ice = run.tick(69000.0).alerts
    await expectWarningText(at(ice, 0), {"en": "Ice on you", "ko": "얼음"})
    let secondSeal = run.log(108900.0, Input.cast("857D", boss, None, None)).alerts
    await expectWarningText(
      at(secondSeal, 0),
      {"en": "Ice towers with Another", "ko": "얼음 기둥 +Another"},
    )
  },
)

[
  {
    "seen": "cast",
    "atMs": 41000.0,
    "input": Input.cast("857D", boss, None, None),
    "alerts": [{"messageKey": "sealFire", "values": {"buddy": other.name}, "severity": "alert"}],
  },
  {
    "seen": "impact",
    "atMs": 45100.0,
    "input": Input.action("857D", boss, Some({targetIndex: 2.0, targetCount: 8.0})),
    "alerts": [],
  },
]->Array.forEach(sample => {
  let atMs = sample["atMs"]
  let input = sample["input"]
  let alerts = sample["alerts"]
  let seen = sample["seen"]
  check(
    "zurvan-un",
    `clears a Broken Seal assignment when only its ${Driver.text(seen)} is observed`,
    () => {
      let run = driver()
      run.log(100.0, tether("0005", other, player))->ignore
      run.log(200.0, Input.gain("477", boss, player, Some("00"), Some(60.0)))->ignore
      run.tick(2200.0)->ignore
      partial(run.log(atMs, input).alerts, alerts)
      run.log(67000.0, Input.gain("478", boss, player, Some("00"), Some(60.0)))->ignore
      run.tick(69000.0)->ignore
      partial(
        run.log(108900.0, Input.cast("857D", boss, None, None)).alerts,
        [{"messageKey": "checkSeal", "severity": "alert"}],
      )
    },
  )
})

check(
  "zurvan-un",
  "keeps the first assigned buddy and announces the first color once per seal",
  () => {
    let run = driver()
    run.log(100.0, tether("0005", other, player))->ignore
    equal(run.log(150.0, tether("0005", player, other)).alerts, [])
    run.log(200.0, Input.gain("477", boss, player, Some("00"), Some(60.0)))->ignore
    run.log(300.0, Input.gain("478", boss, player, Some("00"), Some(60.0)))->ignore
    partial(run.tick(2200.0).alerts, [{"messageKey": "fireOnYou"}])
    equal(run.tick(2300.0).alerts, [])
    run.log(3200.0, Input.gain("477", boss, player, Some("00"), Some(57.0)))->ignore
    equal(run.tick(5200.0).alerts, [])
    partial(
      run.log(41000.0, Input.cast("857D", boss, None, None)).alerts,
      [{"messageKey": "sealFire", "values": {"buddy": other.name}}],
    )
  },
)

check("zurvan-un", "an interrupted seal cannot bring the next color cue forward", () => {
  let run = driver()
  run.log(100.0, Input.gain("477", boss, player, Some("00"), Some(60.0)))->ignore
  run.log(400.0, Input.action("857D", boss, None))->ignore
  run.log(800.0, Input.gain("478", boss, player, Some("00"), Some(60.0)))->ignore
  equal(run.tick(2100.0).alerts, [])
  partial(run.tick(2800.0).alerts, [{"messageKey": "iceOnYou"}])
})

check("zurvan-un", "fresh assignments win after both Broken Seal signals are lost", () => {
  let run = driver()
  run.log(100.0, tether("0005", other, player))->ignore
  run.log(200.0, Input.gain("477", boss, player, Some("00"), Some(60.0)))->ignore
  run.tick(2200.0)->ignore
  run.log(67000.0, Input.gain("478", boss, player, Some("00"), Some(60.0)))->ignore
  run.log(67100.0, tether("0005", another, player))->ignore
  partial(run.tick(69000.0).alerts, [{"messageKey": "iceOnYou"}])
  partial(
    run.log(108900.0, Input.cast("857D", boss, None, None)).alerts,
    [{"messageKey": "sealIce", "values": {"buddy": another.name}}],
  )
})

check("zurvan-un", "a new tether alone cannot inherit an expired color", () => {
  let run = driver()
  run.log(200.0, Input.gain("477", boss, player, Some("00"), Some(60.0)))->ignore
  run.tick(2200.0)->ignore
  run.log(67000.0, tether("0005", another, player))->ignore
  partial(
    run.log(108900.0, Input.cast("857D", boss, None, None)).alerts,
    [{"messageKey": "checkSeal"}],
  )
})
