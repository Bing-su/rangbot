open EncounterTimelineScenario
let entry = registration("dt-alliance-windurst-third-walk")
let registration = entry
let driver = () => {
  let run = createDriver(registration, "windurst", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "558"}))->ignore
  run
}
[(199.0, 28701.0), (200.0, 15700.0), (23199.0, 15700.0), (23200.0, 5700.0)]->Array.forEach(((
  atMs,
  remainingMs,
)) =>
  check(
    "windurst-third-walk",
    `keeps Shinryu's first attack synchronization window at ${Driver.text(atMs)} ms`,
    () => {
      let run = driver()
      run.log(0.0, "SystemLogMessage 29:80000001:7DC:0:1592:0")->ignore
      run.log(atMs, Input.action("BFD1", {id: "40000001", name: "Shinryu Paradox"}, None))->ignore
      equal(remaining(run, "/cosmic-breath-cosmic-tail-40289"), Some(remainingMs))
      equal(run.failures, [])
    },
  )
)

[
  ("1594", "shantotto", "C40B", "Shantotto the Demon", 159200.0),
  ("1597", "alexander", "C3E9", "Alexander Resurrected", 200300.0),
  ("1591", "promathia", "C4AB", "Promathia", 312400.0),
  ("1592", "king", "BFF3", "Hollow King", 211200.0),
]->Array.forEach(((seal, phase, ability, name, offset)) =>
  check(
    "windurst-third-walk",
    `starts on seal ${seal} and recovers independently at ${phase}`,
    () => {
      let normal = driver()
      let started = normal.log(1000.0, `SystemLogMessage 29:80000001:7DC:0:${seal}:F`)
      equal(
        timelineFrame(started)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some(`${phase}/arena`),
      )
      let late = driver()
      let recovered = late.log(1000.0, Input.action(ability, {id: "40000001", name}, None))
      equal(
        timelineFrame(recovered)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some(`${phase}/arena`),
      )
      equal(
        timelineFrame(recovered)
        ->Option.map(frame => frame.TimelineState.clocks)
        ->Option.map(values => values->Array.some(({originMs}) => originMs == 1000.0 -. offset)),
        true,
      )
      equal(
        timelineFrame(recovered)->Option.flatMap(frame => frame.TimelineState.timelineError),
        None,
      )
    },
  )
)

checkAsync(
  "windurst-third-walk",
  "delivers the delayed Divine Arrow reminder in both languages",
  async () => {
    let run = driver()
    run.log(100.0, "TargetIcon 1B:10000001:Player:0000:0000:02B3:0000:0000:0000")->ignore
    equal(run.tick(6099.0).alerts, [])
    let alert = EncounterScenario.at(run.tick(6100.0).alerts, 0)
    partial(alert, {"messageKey": "arrowClockwise", "dueMs": 6100.0})
    if alert.speechKey == None {
      JsError.throwWithMessage("Missing Divine Arrow reminder")
    }
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    [("en", "Get Behind => Clockwise"), ("ko", "뒤로 이동 => 시계방향")]->Array.forEach(((
      language,
      expected,
    )) => {
      equal(translatedMessage(i18n, alert.messageKey, Some({language: language})), Some(expected))
      equal(
        translatedMessage(i18n, alert.speechKey->Option.getOrThrow, Some({language: language})),
        Some(expected),
      )
    })
  },
)

let platformPlayer: Input.actor = {id: "10000001", name: "Player"}
let promathia: Input.actor = {id: "40000001", name: "Promathia"}
let platformChange = Input.gain("A12", promathia, platformPlayer, None, None)
let promathiaPlatformDriver = () => {
  let run = driver()
  let player = platformPlayer
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": 24.0,
    }),
  )->ignore
  let (primary, secondary) = Input.twoTargetRows("C4A7", promathia, "0010")
  let first = run.request(Some(run.log(100.0, secondary)))
  equal(run.log(110.0, primary).positionRequests, [])
  run.reply(
    150.0,
    first,
    PositionQuery.Positions({
      positions: [{actorId: player.id, sampledAtMs: 140.0, x: -831.0, y: -826.0}],
    }),
  )->ignore
  let cast = Input.cast("C4B0", {id: "40000002", name: "Empty Thinker"}, None, None)
  let northWest = cast->String.replace(":1.50:0:0:0:0", ":1.50:-831:-826:0:0")
  let northEast = cast->String.replace(":1.50:0:0:0:0", ":1.50:-808:-826:0:0")
  (run, northWest, northEast)
}
check(
  "windurst-third-walk",
  "suppresses platform calls during and after an unsuccessful refresh",
  () => {
    let (run, northWest, northEast) = promathiaPlatformDriver()
    equal(run.log(180.0, northEast).alerts, [])
    run.log(200.0, platformChange)->ignore
    equal(run.log(210.0, northWest).alerts, [])
    run.request(Some(run.tick(700.0)))->ignore
    run.tick(1700.0)->ignore
    equal(run.log(1800.0, northWest).alerts, [])
  },
)

check("windurst-third-walk", "uses only positions sampled after the latest platform change", () => {
  let (run, northWest, northEast) = promathiaPlatformDriver()
  run.log(1900.0, platformChange)->ignore
  let older = run.request(Some(run.tick(2400.0)))
  partial(older, {"notBeforeMs": 1900.0})
  run.log(2450.0, platformChange)->ignore
  run.reply(
    2500.0,
    older,
    PositionQuery.Positions({
      positions: [{actorId: platformPlayer.id, sampledAtMs: 2440.0, x: -831.0, y: -826.0}],
    }),
  )->ignore
  equal(run.log(2510.0, northWest).alerts, [])
  let refresh = run.request(Some(run.tick(2950.0)))
  partial(refresh, {"notBeforeMs": 2450.0})
  run.reply(
    3000.0,
    refresh,
    PositionQuery.Positions({
      positions: [{actorId: platformPlayer.id, sampledAtMs: 2990.0, x: -808.0, y: -826.0}],
    }),
  )->ignore
  equal(run.log(3010.0, northWest).alerts, [])
  partial(run.log(3020.0, northEast).alerts, [{"messageKey": "global.clockwise", "dueMs": 3020.0}])
})

check(
  "windurst-third-walk",
  "does not infer Shinryu's opening from a recurring attack without arena progress",
  () => {
    let run = driver()
    let boss: Input.actor = {id: "40000001", name: "Shinryu Paradox"}
    run.log(3000.0, Input.action("BFD1", boss, None))->ignore
    equal(run.upcoming(), [])
    run.log(13200.0, Input.action("BFD4", boss, None))->ignore
    equal(run.upcoming(), [])
  },
)

check(
  "windurst-third-walk",
  "preserves the order of Fire directions when a tether position is missing",
  () => {
    let run = driver()
    let boss: Input.actor = {id: "40000001", name: "Shantotto the Demon"}
    run.log(0.0, "SystemLogMessage 29:80000001:7DC:0:1594:0")->ignore
    run.log(100.0, Input.cast("C418", boss, None, None))->ignore
    run.log(110.0, "271 10F:40000010:0:00:00:100:100:0")->ignore
    run.log(
      120.0,
      "Tether 23:40000010:Ley Line:40000011:Ley Line:0000:0000:017F:00000000:0000:0000",
    )->ignore
    run.log(130.0, "271 10F:40000011:0:00:00:100:90:0")->ignore
    run.log(140.0, "271 10F:40000012:0:00:00:90:90:0")->ignore
    run.log(
      150.0,
      "Tether 23:40000011:Ley Line:40000012:Ley Line:0000:0000:0180:00000000:0000:0000",
    )->ignore
    run.log(200.0, Input.cast("C419", boss, None, None))->ignore
    partial(run.log(300.0, Input.action("C419", boss, None)).alerts, [{"messageKey": "nextCircle"}])
    run.log(2000.0, Input.cast("C41A", boss, None, None))->ignore
    partial(
      run.log(2100.0, Input.action("C41A", boss, None)).alerts,
      [{"messageKey": "fireDirection", "values": {"direction": "W"}}],
    )
  },
)

check(
  "windurst-third-walk",
  "recovers the later Fire sequence from Blizzard when the last fire impact was lost",
  () => {
    let run = driver()
    let boss: Input.actor = {id: "40000001", name: "Shantotto the Demon"}
    run.log(100.0, Input.cast("C418", boss, None, None))->ignore
    for roundIndex in 0 to 4 - 1 {
      let index = Int.toFloat(roundIndex)
      run.log(
        200.0 +. index *. 1000.0,
        Input.cast(index == 0.0 ? "C419" : "C41A", boss, None, None),
      )->ignore
    }
    run.log(5000.0, Input.action("C41B", boss, None))->ignore
    run.log(10000.0, Input.cast("C418", boss, None, None))->ignore
    for roundIndex in 0 to 6 - 1 {
      let index = Int.toFloat(roundIndex)
      let ability = index == 0.0 ? "C419" : "C41A"
      run.log(11000.0 +. index *. 2000.0, Input.cast(ability, boss, None, None))->ignore
      run.log(12000.0 +. index *. 2000.0, Input.action(ability, boss, None))->ignore
    }
    equal(run.alerts->Array.filter(alert => alert.messageKey == "global.getOut"), [])
    equal(run.tick(22499.0).alerts, [])
    partial(run.tick(22500.0).alerts, [{"messageKey": "global.getOut", "dueMs": 22500.0}])
  },
)

check(
  "windurst-third-walk",
  "starts a new ley-line sequence without carrying a partial Fire count",
  () => {
    let run = driver()
    let boss: Input.actor = {id: "40000001", name: "Shantotto the Demon"}
    run.log(100.0, Input.cast("C419", boss, None, None))->ignore
    run.log(200.0, Input.cast("C41A", boss, None, None))->ignore
    run.log(300.0, Input.cast("C418", boss, None, None))->ignore
    partial(
      run.session.sharedState,
      {"fireCount": 0.0, "fireDirections": [], "leyLineActive": true},
    )
  },
)

check(
  "windurst-third-walk",
  "collects Divine Spear headings before the original 500 ms call",
  () => {
    let run = driver()
    let boss: Input.actor = {id: "40000001", name: "Alexander Resurrected"}
    ["0:360:0:0.785", "0:360:0:-0.785", "0:340:0:0", "0:380:0:0"]->Array.forEachWithIndex((
      position,
      ordinal,
    ) => {
      let index = Int.toFloat(ordinal)
      run.log(
        90.0 +. index,
        `263 107:4000000${Driver.text(index +. 2.0)}:C3DF:${Driver.text(position)}`,
      )->ignore
    })
    run.log(100.0, Input.cast("C3DF", boss, None, None))->ignore
    equal(run.tick(599.0).alerts, [])
    partial(
      run.tick(600.0).alerts,
      [{"messageKey": "spearClose", "values": {"direction": "N"}, "dueMs": 600.0}],
    )
    run.tick(10100.0)->ignore
    run.log(20000.0, Input.cast("C3DF", boss, None, None))->ignore
    partial(run.tick(20500.0).alerts, [{"messageKey": "avoidSpears"}])
  },
)

[
  (false, "avoidSpears", None),
  (true, "spearClose", Some(ContentRuntime.Text("N"))),
]->Array.forEach(((complete, key, direction)) =>
  check(
    "windurst-third-walk",
    `counts distinct Divine Spear actors (complete: ${Driver.text(complete)})`,
    () => {
      let run = driver()
      run.log(90.0, "263 107:4ABC0002:C3DF:0:360:0:0.785")->ignore
      run.log(91.0, "263 107:4abc0002:C3DF:0:360:0:0.785")->ignore
      run.log(92.0, "263 107:40000003:C3DF:0:340:0:0")->ignore
      run.log(93.0, "263 107:40000004:C3DF:0:380:0:0")->ignore
      if complete {
        run.log(94.0, "263 107:40000005:C3DF:0:360:0:-0.785")->ignore
      }
      run.log(
        100.0,
        Input.cast("C3DF", {id: "40000001", name: "Alexander Resurrected"}, None, None),
      )->ignore
      equal(run.tick(599.0).alerts, [])
      partial(run.tick(600.0).alerts, [{"messageKey": key, "dueMs": 600.0}])
      equal(
        alertValues(run.session.alerts->Array.get(0))->Option.flatMap(
          values => values->Dict.get("direction"),
        ),
        direction,
      )
    },
  )
)

checkAsync(
  "windurst-third-walk",
  "combines Malevolent Blessing with Wheel at the original six-second delay",
  async () => {
    let run = driver()
    let source: Input.actor = {id: "40000001", name: "Promathia"}
    run.log(100.0, Input.cast("C491", source, None, None))->ignore
    run.log(200.0, Input.action("C491", source, None))->ignore
    equal(run.log(400.0, Input.cast("C497", source, None, None)).alerts, [])
    run.log(5000.0, Input.action("C497", source, None))->ignore
    equal(run.tick(6199.0).alerts, [])
    let alert = EncounterScenario.at(run.tick(6200.0).alerts, 0)
    partial(alert, {"messageKey": "wheelRight", "dueMs": 6200.0})
    if alert.speechKey == None {
      JsError.throwWithMessage("Missing Wheel reminder")
    }
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    [("en", "Out of Melee + Right"), ("ko", "근접범위 밖으로 + 오른쪽")]->Array.forEach(((
      language,
      expected,
    )) => {
      equal(translatedMessage(i18n, alert.messageKey, Some({language: language})), Some(expected))
      equal(
        translatedMessage(i18n, alert.speechKey->Option.getOrThrow, Some({language: language})),
        Some(expected),
      )
    })
  },
)

check(
  "windurst-third-walk",
  "recovers Promathia at Deadly Rebirth and keeps the staggered Explosion calls",
  () => {
    let run = driver()
    let source: Input.actor = {id: "40000001", name: "Promathia"}
    run.log(100.0, Input.action("C4AB", source, None))->ignore
    run.log(200.0, Input.cast("C48E", source, None, None))->ignore
    run.log(300.0, Input.cast("C490", source, None, None))->ignore
    run.log(301.0, "263 107:40000002:C490:-820:-835:0:0")->ignore
    run.log(302.0, "263 107:40000003:C490:-820:-805:0:0")->ignore
    partial(
      run.tick(800.0).alerts,
      [{"messageKey": "explosionPair", "values": {"first": "E", "second": "W"}, "dueMs": 800.0}],
    )
    run.log(3300.0, Input.cast("C490", source, None, None))->ignore
    run.log(3301.0, "263 107:40000002:C490:-807:-828:0:0")->ignore
    run.log(3302.0, "263 107:40000003:C490:-833:-813:0:0")->ignore
    equal(run.tick(4899.0).alerts, [])
    partial(
      run.tick(4900.0).alerts,
      [{"messageKey": "explosionPair", "values": {"first": "NW", "second": "SE"}, "dueMs": 4900.0}],
    )
  },
)

[
  ([(-820.0, -835.0)], "avoidExplosions", None),
  ([(-820.0, -835.0), (-807.0, -828.0)], "avoidExplosions", None),
  ([(-820.0, -835.0), (-820.0, -805.0), (-807.0, -828.0)], "avoidExplosions", None),
  (
    [(-820.0, -835.0), (-820.0, -835.0), (-820.0, -805.0), (-820.0, -805.0)],
    "explosionPair",
    Some(dict{"first": ContentRuntime.Text("E"), "second": Text("W")}),
  ),
  (
    [(-820.0, -835.0), (-807.0, -828.0), (-807.0, -813.0), (-820.0, -805.0)],
    "explosionPair",
    Some(dict{"first": ContentRuntime.Text("SW"), "second": Text("NW")}),
  ),
]->Array.forEach(((positions, key, values)) =>
  check(
    "windurst-third-walk",
    `checks distinct Explosion positions: ${Driver.text(positions)}`,
    () => {
      let run = driver()
      run.log(100.0, Input.cast("C48E", promathia, None, None))->ignore
      run.log(200.0, Input.cast("C490", promathia, None, None))->ignore
      positions->Array.forEachWithIndex(
        ((x, y), ordinal) => {
          let index = Int.toFloat(ordinal)
          run.log(
            201.0 +. index,
            `263 107:40000002:C490:${Driver.text(x)}:${Driver.text(y)}:0:0`,
          )->ignore
        },
      )
      equal(run.tick(699.0).alerts, [])
      partial(run.tick(700.0).alerts, [{"messageKey": key, "dueMs": 700.0}])
      equal(alertValues(run.session.alerts->Array.get(0)), values)
    },
  )
)

check("windurst-third-walk", "advances through arena seals and resets on a wipe", () => {
  let run = driver()
  [
    ("1594", "shantotto"),
    ("1597", "alexander"),
    ("1591", "promathia"),
    ("1592", "king"),
  ]->Array.forEachWithIndex(((seal, phase), ordinal) => {
    let index = Int.toFloat(ordinal)
    let frame = run.log(
      1000.0 +. index *. 600000.0,
      `SystemLogMessage 29:80000001:7DC:0:${Driver.text(seal)}:F`,
    )
    equal(
      timelineFrame(frame)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some(`${Driver.text(phase)}/arena`),
    )
  })
  let wiped = run.log(1810000.0, "SystemLogMessage 29:80000001:7DE:0:1592:F")
  equal(timelineFrame(wiped)->Option.flatMap(frame => frame.TimelineState.phaseId), None)
})

check("windurst-third-walk", "keeps Penance active until five seconds after the laser hit", () => {
  let run = driver()
  let boss: Input.actor = {id: "40000001", name: "Promathia"}
  let link: Input.actor = {id: "40000002", name: "Link Of Promathia"}
  run.log(100.0, Input.cast("C49C", link, None, None))->ignore
  let (primary, secondary) = Input.twoTargetRows("C492", boss, "0011")
  run.log(200.0, primary)->ignore
  run.log(210.0, secondary)->ignore
  run.log(5000.0, Input.action("C49C", link, None))->ignore
  partial(run.tick(6200.0).alerts, [{"messageKey": "bastionLasers"}])
  equal(run.tick(6210.0).alerts, [])
  run.tick(10000.0)->ignore
  run.log(12000.0, Input.action("C492", boss, None))->ignore
  partial(run.tick(18000.0).alerts, [{"messageKey": "bastion"}])
})

[
  (
    "alexander",
    Input.cast("C3E5", {id: "40000002", name: "Alexander Resurrected"}, None, None),
    142600.0,
    "perfect-defense-21485",
    5900.0,
  ),
  (
    "promathia",
    Input.action("C4A9", {id: "40000003", name: "Promathia"}, None),
    115200.0,
    "false-genesis-31238",
    8600.0,
  ),
]->Array.forEach(((phase, anchor, offset, row, remainingMs)) =>
  check("windurst-third-walk", `recovers ${phase} without its seal after game combat ends`, () => {
    let run = driver()
    run.log(1000.0, "SystemLogMessage 29:80000001:7DC:0:1594:F")->ignore
    run.log(1100.0, "260 104:1:1:1:1")->ignore
    run.log(1200.0, "260 104:0:1:1:0")->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("shantotto/arena"),
    )
    run.log(1500.0, "260 104:0:0:0:1")->ignore
    equal(running(run.session), Some(false))
    equal(run.upcoming(), [])
    run.log(2000.0, anchor)->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some(`${phase}/arena`),
    )
    equal(
      timelineFrame(run.session)
      ->Option.map(frame => frame.TimelineState.clocks)
      ->Option.map(values => values->Array.some(({originMs}) => originMs == 2000.0 -. offset)),
      true,
    )
    contains(run.upcoming(), {"id": `${phase}/arena/${row}`, "remainingMs": remainingMs})
  })
)

check(
  "windurst-third-walk",
  "keeps the timeline when the first game-combat snapshot is out of combat",
  () => {
    let run = driver()
    run.log(1000.0, "SystemLogMessage 29:80000001:7DC:0:1594:F")->ignore
    run.log(1100.0, "260 104:0:0:1:1")->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("shantotto/arena"),
    )
  },
)

check(
  "windurst-third-walk",
  "keeps the timeline when the first snapshot after an observation gap is out of combat",
  () => {
    let run = driver()
    run.log(1000.0, "SystemLogMessage 29:80000001:7DC:0:1594:F")->ignore
    run.log(1100.0, "260 104:1:1:1:1")->ignore
    run.next(Driver.wire({"kind": "combatStateUnavailable", "elapsedMs": 1200.0}))->ignore
    run.log(1300.0, "260 104:0:0:1:1")->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("shantotto/arena"),
    )
  },
)

[
  ("1594", "shantotto", "Shantotto the Demon", "C410", 334800.0, "aero-dynamics-11994", 900.0),
  ("1597", "alexander", "Alexander Resurrected", "C3F3", 426900.0, "divine-bolt-22817", 100.0),
  ("1591", "promathia", "Promathia", "C48D", 475600.0, "earthbound-heaven-33320", 5100.0),
  ("1592", "king", "Hollow King", "C013", 504000.0, "burst-2-medium-43490", 2000.0),
]->Array.forEach(((seal, phase, name, ability, due, next, remainingMs)) =>
  check("windurst-third-walk", `corrects the next repeat prediction in ${seal} (${phase})`, () => {
    let run = driver()
    run.log(1000.0, `SystemLogMessage 29:80000001:7DC:0:${seal}:F`)->ignore
    run.log(1000.0 +. due -. 2000.0, Input.action(ability, {id: "40000001", name}, None))->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.timelineError),
      None,
    )
    contains(
      run.upcoming(),
      {"id": `${phase}/arena/loop/cycle/${next}`, "remainingMs": remainingMs},
    )
  })
)

check("windurst-third-walk", "the explosion closes a delayed Wheel before its reminder", () => {
  let run = driver()
  let boss: Input.actor = {id: "40000001", name: "Promathia"}
  run.log(100.0, Input.action("C491", boss, None))->ignore
  run.log(6100.0, Input.action("C493", boss, None))->ignore
  equal(run.tick(6100.0).alerts, [])
})

check("windurst-third-walk", "a missed Blessing hit cannot direct the next Bastion", () => {
  let run = driver()
  let boss: Input.actor = {id: "40000001", name: "Promathia"}
  run.log(100.0, Input.cast("C491", boss, None, None))->ignore
  run.log(200.0, Input.action("C491", boss, None))->ignore
  run.log(300.0, Input.cast("C497", boss, None, None))->ignore
  partial(run.tick(6200.0).alerts, [{"messageKey": "wheelRight"}])
  run.log(10900.0, Input.action("C493", boss, None))->ignore
  run.log(13800.0, Input.action("C492", boss, None))->ignore
  partial(run.tick(19800.0).alerts, [{"messageKey": "bastion"}])
})

check("windurst-third-walk", "an older Blessing cleanup preserves the new safe side", () => {
  let run = driver()
  run.log(1000.0, Input.action("C491", promathia, None))->ignore
  run.log(1500.0, Input.action("C496", promathia, None))->ignore
  run.log(4000.0, Input.cast("C497", promathia, None, None))->ignore
  partial(run.tick(7000.0).alerts, [{"messageKey": "wheelRight"}])
})

check("windurst-third-walk", "an older Penance cleanup preserves the new lasers", () => {
  let run = driver()
  let link: Input.actor = {id: "40000002", name: "Link Of Promathia"}
  run.log(1000.0, Input.action("C491", promathia, None))->ignore
  run.log(1500.0, Input.action("C49C", link, None))->ignore
  run.log(4000.0, Input.cast("C49C", link, None, None))->ignore
  partial(run.tick(7000.0).alerts, [{"messageKey": "wheelLasers"}])
})

check("windurst-third-walk", "consumes personal Comet evidence at each delayed call", () => {
  let run = createDriver(registration, "windurst-comet", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "558"}))->ignore
  run.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  let mark = id => `TargetIcon 1B:${id}:Target:0000:0000:0158:0000:0000:0000`
  run.log(100.0, mark("10000002"))->ignore
  run.log(599.0, mark("10000001"))->ignore
  partial(run.tick(600.0).alerts, [{"messageKey": "global.tankCleaveOnYou"}])
  run.log(5100.0, mark("10000002"))->ignore
  partial(run.tick(5600.0).alerts, [{"messageKey": "global.avoidTankCleaves"}])
  equal(run.failures, [])
})
