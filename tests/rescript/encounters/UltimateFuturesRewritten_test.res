open EncounterTimelineScenario
let registration = registration("dt-ultimate-futures-rewritten")
let futures = registration
let fatebreaker: Input.actor = {id: "40000001", name: "Fatebreaker"}
let shiva: Input.actor = {id: "40000002", name: "Usurper of Frost"}
let image: Input.actor = {id: "40000003", name: "Oracle's Reflection"}
let light: Input.actor = {id: "40000004", name: "Holy Light"}
let pandora: Input.actor = {id: "40000005", name: "Pandora"}
let local: Input.actor = {id: "10000001", name: "Player"}
let tank: Input.actor = {id: "10000002", name: "Tank"}
let enter = (~job=24.0, ~strategy="aacc", ()) => {
  let run = createDriver(
    futures,
    "fru",
    Some("en"),
    Some(dict{"dt-ultimate-futures-rewritten.sinboundRotate": strategy}),
  )
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4D6")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": local.id,
      "playerName": local.name,
      "job": job,
    }),
  )->ignore
  run
}
let conceal = actorId => `273 111:${actorId}:003F:4:0:0:0`
let placement = (actorId, heading) => `271 10F:${actorId}:${Driver.text(heading)}:00:00:100:100:0`
let tether = (id, target: Input.actor, ~source: Input.actor=fatebreaker) =>
  `Tether 23:${Driver.text(source.id)}:${Driver.text(source.name)}:${Driver.text(
      target.id,
    )}:${Driver.text(target.name)}:0000:0000:${id}:00000000:0000:0000`
let marker = (id, targetId, name) =>
  `TargetIcon 1B:${targetId}:${name}:0000:0000:${id}:0000:0000:0000`
let icicle = (id, y) => `263 107:${id}:9D06:100:${Driver.text(y)}:0:0`
checkAsync(
  "futures-rewritten",
  "preserves the original display shorthand for an English composite timeline label",
  async () => {
    let en = await ContentRuntime.createI18n("en", futures.catalogs)
    equal(
      translatedTimeline(en, "The Path of Darkness + The Path of Light", None),
      Some("(exa-lines)"),
    )
  },
)

check(
  "futures-rewritten",
  "uses observed HP-gate signals for phase clocks and keeps the Junction warning five seconds after Ice Veil",
  () => {
    let run = enter()
    run.log(100.0, "260 104:0:0:1:1")->ignore
    run.log(200.0, "260 104:1:1:1:1")->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p1/fight"),
    )
    run.log(165000.0, "257 101:800375A9:00020001:17:F3:0000")->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p2/fight"),
    )
    run.log(355000.0, Input.action("9D21", shiva, None))->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("intermission/fight"),
    )
    run.log(420000.0, "Death 19:40000006:Ice Veil:10000001:Player")->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p3/fight"),
    )
    equal(run.tick(424999.0).alerts, [])
    partial(run.tick(425000.0).alerts, [{"messageKey": "global.bigAoe", "dueMs": 425000.0}])
    run.log(610000.0, Input.cast("9D36", shiva, None, None))->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p4/fight"),
    )
  },
)

check(
  "futures-rewritten",
  "recovers the intermission from the first crystal hit without Swelling Frost",
  () => {
    let run = enter()
    run.log(100.0, "260 104:0:0:1:1")->ignore
    run.log(200.0, "260 104:1:1:1:1")->ignore
    run.log(200200.0, "257 101:800375A9:00020001:17:F3:0000")->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p2/fight"),
    )
    let crystal: Input.actor = {id: "40000006", name: "Crystal of Darkness"}
    let recovered = run.log(424600.0, Input.action("9D42", crystal, None))
    equal(
      timelineFrame(recovered)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("intermission/fight"),
    )
    equal(remaining(run, "/hiemal-storm-4254"), Some(1000.0))
    run.log(429800.0, Input.action("9D42", crystal, None))->ignore
    equal(remaining(run, "/hiemal-storm-4318"), Some(2200.0))
  },
)

check(
  "futures-rewritten",
  "ignores the reused cutscene signal early and enters Pandora through the cutscene",
  () => {
    let run = enter()
    run.log(1000.0, Input.cast("9D36", shiva, None, None))->ignore
    let directive = "273 111:40000001:0197:1E43:0:0:0"
    run.log(101000.0, directive)->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p4/fight"),
    )
    run.log(143000.0, directive)->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("cutscene/fight"),
    )
    run.log(215000.0, Input.cast("9D72", pandora, None, None))->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p5/fight"),
    )
    partial(
      EncounterScenario.at(run.upcoming(), 0),
      {"id": "p5/fight/fulgent-blade-10408", "remainingMs": 6000.0},
    )
  },
)

check(
  "futures-rewritten",
  "uses the unique Pandora's Box checkpoint when earlier transition evidence was missed",
  () => {
    let run = enter()
    run.log(1000.0, Input.cast("9D72", pandora, None, None))->ignore
    equal(timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId), None)
    run.log(2000.0, Input.action("9D86", pandora, None))->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p5/fight"),
    )
    partial(
      EncounterScenario.at(run.upcoming(), 0),
      {"id": "p5/fight/pandora-s-box-11417", "remainingMs": 0.0},
    )
    partial(
      EncounterScenario.at(run.upcoming(), 1),
      {"id": "p5/fight/fulgent-blade-11538", "remainingMs": 12100.0},
    )
  },
)

check(
  "futures-rewritten",
  "recovers a missed Fulgent Blade cast from its hit only after the cutscene",
  () => {
    let run = enter()
    run.log(1000.0, Input.cast("9D36", shiva, None, None))->ignore
    run.log(130000.0, Input.action("9D72", pandora, None))->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p4/fight"),
    )
    run.log(150000.0, Input.action("9D28", shiva, None))->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("cutscene/fight"),
    )
    run.log(222000.0, Input.action("9D72", pandora, None))->ignore
    partial(
      EncounterScenario.at(run.upcoming(), 0),
      {"id": "p5/fight/fulgent-blade-10408", "remainingMs": 0.0},
    )
  },
)

checkAsync(
  "futures-rewritten",
  "resolves Conceal from three distinct placed axes and renders both content locales",
  async () => {
    let run = enter()
    run.log(100.0, placement("40000011", Math.Constants.pi))->ignore
    run.log(110.0, placement("40000012", Math.Constants.pi /. 2.0))->ignore
    run.log(120.0, placement("40000013", 3.0 *. Math.Constants.pi /. 4.0))->ignore
    run.log(200.0, Input.cast("9CDB", fatebreaker, None, None))->ignore
    run.log(300.0, conceal("40000011"))->ignore
    equal(run.log(320.0, conceal("40000011")).alerts, [])
    equal(run.log(330.0, conceal("40000012")).alerts, [])
    let alert = EncounterScenario.at(run.log(340.0, conceal("40000013")).alerts, 0)
    partial(alert, {"messageKey": "concealSafe", "dueMs": 340.0, "durationMs": 8000.0})
    let en = await ContentRuntime.createI18n("en", futures.catalogs)
    let ko = await ContentRuntime.createI18n("ko", futures.catalogs)
    let values = renderValues(alert)
    equal(translatedMessage(en, "concealSafe", Some({values: ?values})), Some("SE / NW => Spread"))
    equal(
      translatedMessage(ko, "concealSafe", Some({values: ?values})),
      Some("남동 / 북서 => 산개"),
    )
  },
)

checkAsync(
  "futures-rewritten",
  "counts distinct Fall of Faith tethers only after Burnished Glory",
  async () => {
    let run = enter()
    equal(run.log(100.0, tether("00F9", local)).alerts, [])
    run.log(200.0, Input.cast("9CEA", fatebreaker, None, None))->ignore
    partial(
      run.log(300.0, tether("00F9", local)).alerts,
      [{"messageKey": "faithOnYou", "values": {"number": 1.0}}],
    )
    equal(run.log(350.0, tether("00F9", local)).alerts, [])
    run.log(400.0, tether("011F", tank))->ignore
    run.log(500.0, tether("00F9", tank))->ignore
    let last = EncounterScenario.at(
      run.log(600.0, tether("011F", {id: "10000004", name: "Fourth"})).alerts,
      0,
    )
    partial(last, {"messageKey": "faithOrder", "durationMs": 12200.0, "dueMs": 600.0})
    let ko = await ContentRuntime.createI18n("ko", futures.catalogs)
    equal(
      translatedMessage(ko, "faithOrder", Some({values: ?renderValues(last)})),
      Some("불 => 번개 => 불 => 번개"),
    )
  },
)

check(
  "futures-rewritten",
  "Fall of Faith retains distinct sources across repeated Glory casts",
  () => {
    let run = enter()
    let inputs = [
      Replay.raw(Input.zone(1.0, 0.0, "4D6")),
      Replay.raw({
        "kind": "playerSnapshot",
        "sequence": 2.0,
        "elapsedMs": 0.0,
        "playerId": local.id,
        "playerName": local.name,
        "job": 24.0,
      }),
    ]
    let observe = (at, line) => {
      let sequence = Int.toFloat(inputs->Array.length + 1)
      inputs->Array.push(Replay.raw(Input.log(sequence, at, line)))->ignore
      run.log(at, line)
    }
    let clone: Input.actor = {id: "40000011", name: "Fatebreaker's Image"}
    let glory = Input.cast("9CEA", fatebreaker, None, None)
    observe(100.0, glory)->ignore
    observe(200.0, tether("00F9", local))->ignore
    observe(300.0, glory)->ignore
    equal(observe(350.0, tether("00F9", local)).alerts, [])
    equal(observe(360.0, tether("00F9", local, ~source=image)).alerts, [])
    partial(
      observe(400.0, tether("00F9", local, ~source=clone)).alerts,
      [{"messageKey": "faithOnYou", "values": {"number": 2.0, "element": "fire"}}],
    )
    observe(500.0, tether("011F", local))->ignore
    partial(
      observe(600.0, tether("011F", tank)).alerts,
      [
        {
          "messageKey": "faithOrder",
          "values": {
            "first": "fire",
            "second": "fire",
            "third": "lightning",
            "fourth": "lightning",
          },
        },
      ],
    )
    equal(observe(700.0, tether("00F9", tank)).alerts, [])
    let replay = Replay.run(Replay.raw(futures.encounter), Replay.raw(inputs), None)
    equal(replay.frames->Array.flatMap(frame => frame.alerts), run.alerts)
    equal(run.failures, [])
  },
)

checkAsync(
  "futures-rewritten",
  "checks the first Slap target's actual cleanse status before the second cast",
  async () => {
    let run = enter()
    run.log(100.0, Input.cast("9CFF", shiva, Some(tank), None))->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p2/fight"),
    )
    run.log(200.0, Input.gain("1042", shiva, tank, None, None))->ignore
    let alert = EncounterScenario.at(
      run.log(300.0, Input.cast("9D00", shiva, Some(tank), None)).alerts,
      0,
    )
    partial(alert, {"messageKey": "slapCleanse", "severity": "alert"})
    run.log(
      400.0,
      `StatusRemove 1E:1042:Effect:0.00:${Driver.text(shiva.id)}:${Driver.text(
          shiva.name,
        )}:${Driver.text(tank.id)}:${Driver.text(tank.name)}:00:50000:50000`,
    )->ignore
    partial(
      run.log(500.0, Input.cast("9D00", shiva, Some(tank), None)).alerts,
      [{"messageKey": "global.tankBusterOnPlayer", "severity": "alert"}],
    )
    let ko = await ContentRuntime.createI18n("ko", futures.catalogs)
    equal(
      translatedMessage(ko, "slapCleanse", Some({values: ?renderValues(alert)})),
      Some("\"Tank\" 탱버 (에스나?)"),
    )
  },
)

check(
  "futures-rewritten",
  "retains one ordered opposite icicle pair and four distinct Frigid Stone targets",
  () => {
    let run = enter()
    run.log(100.0, Input.cast("9D05", shiva, None, None))->ignore
    run.log(200.0, Input.cast("9D0B", image, None, None))->ignore
    run.log(300.0, icicle("40000021", 115.0))->ignore
    run.log(310.0, icicle("40000021", 115.0))->ignore
    run.log(320.0, icicle("40000022", 85.0))->ignore
    run.log(400.0, marker("0159", local.id, local.name))->ignore
    run.log(410.0, marker("0159", local.id, local.name))->ignore
    run.log(420.0, marker("0159", "10000003", "Third"))->ignore
    run.log(430.0, marker("0159", "10000004", "Fourth"))->ignore
    partial(
      run.log(440.0, marker("0159", "10000005", "Fifth")).alerts,
      [
        {
          "messageKey": "frigidStone",
          "values": {"kick": "getIn", "side": "intercards", "assignment": "dropPuddle"},
        },
      ],
    )
    partial(
      run.log(500.0, Input.action("9D07", image, None)).alerts,
      [
        {
          "messageKey": "heavenlyStrike",
          "durationMs": 3500.0,
          "values": {"first": "N", "second": "S"},
        },
      ],
    )
  },
)

[("aacc", "global.counterclockwise"), ("addposonly", "sinboundAddClockwise")]->Array.forEach(((
  strategy,
  warning,
)) =>
  check(
    "futures-rewritten",
    `uses the ${Driver.text(strategy)} strategy one second after the local knockback`,
    () => {
      let run = enter(~job=24.0, ~strategy, ())
      let holy =
        Input.cast("9D10", image, None, None)->String.replace(":1.50:0:0:0:0", ":1.50:115:100:0:0")
      run.log(100.0, holy)->ignore
      let knockback = Input.action("9D0F", image, None)->String.split("|")
      knockback->Array.setUnsafe(6, local.id)
      knockback->Array.setUnsafe(7, local.name)
      knockback->Array.setUnsafe(30, "100")
      knockback->Array.setUnsafe(31, "85")
      run.log(200.0, knockback->Array.join("|"))->ignore
      equal(run.tick(1199.0).alerts, [])
      partial(run.tick(1200.0).alerts, [{"messageKey": warning, "durationMs": 5000.0}])
    },
  )
)

check("futures-rewritten", "only the Usurper's Mirror cast schedules the one-second bait", () => {
  let run = enter()
  run.log(100.0, Input.cast("9CF3", shiva, None, None))->ignore
  run.log(200.0, Input.cast("9D0B", image, None, None))->ignore
  run.log(300.0, Input.cast("9D0B", shiva, None, None))->ignore
  equal(run.tick(1200.0).alerts, [])
  equal(run.tick(1299.0).alerts, [])
  partial(run.tick(1300.0).alerts, [{"messageKey": "baitCleave", "dueMs": 1300.0}])
  equal(run.failures, [])
})

check(
  "futures-rewritten",
  "distinguishes the two Banish contexts and reads Lightsteeped at the original deadlines",
  () => {
    let run = enter()
    run.log(100.0, Input.cast("9CF3", shiva, None, None))->ignore
    partial(
      run.log(200.0, Input.cast("9D1D", shiva, None, None)).alerts,
      [{"messageKey": "global.spread", "dueMs": 200.0, "severity": "info"}],
    )
    run.log(400.0, Input.cast("9D14", shiva, None, None))->ignore
    run.log(500.0, Input.gain("8D1", shiva, local, Some("02"), None))->ignore
    partial(
      run.log(700.0, Input.action("9D1B", light, None)).alerts,
      [{"messageKey": "middleTowerSoak", "dueMs": 700.0}],
    )
    equal(run.log(800.0, Input.cast("9D1C", shiva, None, None)).alerts, [])
    equal(run.tick(1299.0).alerts, [])
    partial(
      run.tick(1300.0).alerts,
      [
        {
          "messageKey": "afterMiddleTower",
          "dueMs": 1300.0,
          "values": {"movement": "stackWithPartner"},
        },
      ],
    )
  },
)

check("futures-rewritten", "recovers Diamond Dust from impact when its cast was missed", () => {
  let run = enter()
  run.log(100.0, Input.action("9D05", shiva, None))->ignore
  run.log(200.0, Input.cast("9D0A", image, None, None))->ignore
  run.log(300.0, marker("0159", local.id, local.name))->ignore
  run.log(310.0, marker("0159", tank.id, tank.name))->ignore
  run.log(320.0, marker("0159", "10000003", "Third"))->ignore
  partial(
    run.log(330.0, marker("0159", "10000004", "Fourth")).alerts,
    [{"messageKey": "frigidStone", "values": {"kick": "getOut", "assignment": "dropPuddle"}}],
  )
})

check(
  "futures-rewritten",
  "keeps Light Rampant targets across impact and clears them on exit",
  () => {
    let run = enter()
    run.log(100.0, Input.cast("9D14", shiva, None, None))->ignore
    run.log(200.0, marker("0177", local.id, local.name))->ignore
    run.log(300.0, Input.action("9D14", shiva, None))->ignore
    partial(
      run.log(400.0, marker("0177", tank.id, tank.name)).alerts,
      [{"messageKey": "rampantPuddle"}],
    )
    run.log(500.0, Input.action("9D21", shiva, None))->ignore
    equal(run.log(600.0, Input.action("9D1B", light, None)).alerts, [])
  },
)

check("futures-rewritten", "accepts one Holy Light when joining mid-routine", () => {
  let run = enter()
  partial(
    run.log(100.0, Input.action("9D1B", light, None)).alerts,
    [{"messageKey": "middleTowerCheck"}],
  )
  equal(run.log(200.0, Input.action("9D1B", light, None)).alerts, [])
})

check("futures-rewritten", "drops pending Light Rampant Banish after intermission starts", () => {
  let run = enter()
  run.log(100.0, Input.cast("9D14", shiva, None, None))->ignore
  run.log(200.0, Input.cast("9D1C", shiva, None, None))->ignore
  run.log(300.0, Input.action("9D21", shiva, None))->ignore
  equal(run.tick(700.0).alerts, [])
})

check(
  "futures-rewritten",
  "late Diamond Dust recovery cannot erase a newer Rampant assignment",
  () => {
    let run = enter()
    run.log(100.0, Input.cast("9D05", shiva, None, None))->ignore
    run.log(1000.0, Input.cast("9D14", shiva, None, None))->ignore
    run.log(1100.0, marker("0177", local.id, local.name))->ignore
    run.log(1200.0, Input.action("9D05", shiva, None))->ignore
    partial(
      run.log(1300.0, marker("0177", tank.id, tank.name)).alerts,
      [{"messageKey": "rampantPuddle"}],
    )
  },
)

check("futures-rewritten", "a late Rampant target cannot reopen towers after exit", () => {
  let run = enter()
  let (first, late) = Input.twoTargetRows("9D14", shiva, "BE91")
  run.log(100.0, first)->ignore
  run.log(200.0, Input.action("9D21", shiva, None))->ignore
  run.log(300.0, late)->ignore
  equal(run.log(400.0, Input.action("9D1B", light, None)).alerts, [])
})

[
  ("healer", 24.0, tank, "global.tankBusterOnPlayer", "alert"),
  ("dps", 23.0, tank, "global.tankBusterOnPlayer", "alert"),
  ("swap", 19.0, tank, "tankSwap", "alarm"),
  ("self", 19.0, local, "global.tankBusterOnYou", "alert"),
]->Array.forEach(((label, job, target, key, level)) =>
  check("futures-rewritten", "Powder Mark Trail priority for " ++ label, () => {
    let run = enter(~job, ())
    partial(
      run.log(100.0, Input.cast("9CE8", fatebreaker, Some(target), None)).alerts,
      [{"messageKey": key, "severity": level, "dueMs": 100.0}],
    )
  })
)
