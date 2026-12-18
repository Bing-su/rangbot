open EncounterTimelineScenario
let registration = registration("dt-trial-valigarmanda-ex")
let entry = registration
let boss: Input.actor = {id: "40000001", name: "Valigarmanda"}
let sphere: Input.actor = {id: "40000002", name: "Arcane Sphere"}
let beacon: Input.actor = {id: "40000003", name: "Flame-kissed Beacon"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let driver = (~language="en", ~job=JobIds.jobIds.pld->Int.toFloat, ()) => {
  let run = createDriver(entry, "valigarmanda-ex", Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4AC")))->ignore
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
let addSphere = (id, x, y, ~name=sphere.name, ()) => {
  `AddCombatant 03:${id}:${Driver.text(name)}:0:64:0000:0::0:0:1:1:0:0:0:0:${x}:${y}:0:0`
}
[("95C3", "storm", "8FD1", "ice"), ("8FD1", "ice", "95C3", "storm")]->Array.forEach(((
  first,
  firstStep,
  second,
  secondStep,
)) =>
  check(
    "valigarmanda-ex",
    `recovers adds, then follows the observed ${first} route through to Wrath`,
    () => {
      let run = driver()
      equal(
        timelineFrame(run.log(1000.0, Input.action("9692", boss, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some("intermission/beacons"),
      )
      equal(
        run.upcoming()->Array.slice(~start=0, ~end=4)->Array.map(({remainingMs}) => remainingMs),
        [0.0, 2300.0, 3300.0, 9200.0],
      )
      equal(
        timelineFrame(run.log(48000.0, Input.action("9565", beacon, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some("intermission/beacon-cleared"),
      )
      equal(run.upcoming(), [])
      run.log(51700.0, Input.cast("9008", boss, None, None))->ignore
      partial(
        at(run.upcoming(), 0),
        {"id": "intermission/tulidisaster/tulidisaster-cast-10067", "remainingMs": 6700.0},
      )
      equal(
        timelineFrame(run.log(82000.0, Input.cast(first, boss, None, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some("elements/" ++ firstStep),
      )
      equal(
        timelineFrame(run.log(290000.0, Input.cast(second, boss, None, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some("elements/" ++ secondStep),
      )
      equal(
        timelineFrame(run.log(480000.0, Input.cast("9007", boss, None, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some("finale/wrath"),
      )
    },
  )
)

[
  ("95C4", "opening/fire", 5400.0),
  ("9008", "intermission/tulidisaster", 3100.0),
  ("95C3", "elements/storm", 5400.0),
  ("8FD1", "elements/ice", 5400.0),
  ("9007", "finale/wrath", 3300.0),
]->Array.forEach(((ability, phase, delay)) =>
  check(
    "valigarmanda-ex",
    `advances into ${ability}'s schedule from a cold action observation`,
    () => {
      let run = driver(~language="ko", ())
      equal(
        timelineFrame(
          run.log(1000.0, Input.action(ability, {...boss, name: "발리가르만다"}, None)),
        )->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some(phase),
      )
      equal(
        run.upcoming()
        ->Array.find(({remainingMs}) => remainingMs > 0.0)
        ->Option.map(row => row.remainingMs),
        Some(delay),
      )
    },
  )
)

check("valigarmanda-ex", "uses only the extra cast's position for the first feather", () => {
  let run = driver()
  equal(run.log(100.0, Input.cast("901D", boss, None, None)).alerts, [])
  partial(
    run.log(200.0, "263 107:40000010:901D:96:100:0:0").alerts,
    [{"messageKey": "east", "dueMs": 200.0}],
  )
  partial(
    run.log(300.0, "263 107:40000010:901D:104:100:0:0").alerts,
    [{"messageKey": "west", "dueMs": 300.0}],
  )
})

[
  ("EEC", "EF0", "elevatedSpread", "groundSpread"),
  ("EF0", "EEC", "groundSpread", "elevatedSpread"),
]->Array.forEach(((first, second, firstKey, secondKey)) =>
  check(
    "valigarmanda-ex",
    `uses the player's short ${first} debuff, then reverses the instructed tile`,
    () => {
      let run = driver()
      equal(run.log(100.0, Input.action("8FDF", boss, None)).alerts, [])
      run.log(200.0, Input.gain(first, boss, player, Some("0"), Some(59.0)))->ignore
      run.log(300.0, Input.gain(second, boss, player, Some("0"), Some(99.0)))->ignore
      run.log(400.0, Input.gain(second, boss, other, Some("0"), Some(59.0)))->ignore
      partial(
        run.log(500.0, Input.action("8FDF", boss, None)).alerts,
        [{"messageKey": firstKey, "dueMs": 500.0, "durationMs": 10000.0}],
      )
      partial(
        run.log(600.0, Input.action("985A", sphere, None)).alerts,
        [{"messageKey": secondKey, "dueMs": 600.0, "durationMs": 9000.0}],
      )
      let aoe = (sequence, index) =>
        Input.action(
          "985A",
          sphere,
          Some({actionSequence: sequence, targetIndex: index, targetCount: 2.0}),
        )
      equal(run.log(700.0, aoe("8100", 0.0)).alerts, [])
      equal(run.log(1600.0, aoe("8100", 1.0)).alerts, [])
      partial(
        run.log(1600.0, aoe("8101", 0.0)).alerts,
        [{"messageKey": secondKey, "dueMs": 1600.0, "durationMs": 9000.0}],
      )
    },
  )
)

check(
  "valigarmanda-ex",
  "schedules personal movement from the received debuff duration and ignores other players",
  () => {
    let run = driver()
    run.log(100.0, Input.gain("EEE", boss, other, Some("0"), Some(8.0)))->ignore
    run.log(200.0, Input.gain("EEE", boss, player, Some("0"), Some(14.0)))->ignore
    run.log(300.0, Input.gain("EEF", boss, player, Some("0"), Some(19.0)))->ignore
    equal(run.tick(10199.0).alerts, [])
    partial(
      run.tick(10200.0).alerts,
      [{"messageKey": "moveAround", "dueMs": 10200.0, "durationMs": 6000.0}],
    )
    partial(
      run.tick(13300.0).alerts,
      [{"messageKey": "global.spread", "dueMs": 13300.0, "durationMs": 6000.0}],
    )
  },
)

[
  ("en", "Arcane Sphere", "Middle Row, Back Half - elevated tile"),
  ("ko", "입체마법진", "가운데 줄, 뒷부분 - 공중부양 칸"),
]->Array.forEach(((language, name, text)) =>
  checkAsync(
    "valigarmanda-ex",
    `collects only current storm spheres and renders the safe lane in ${language}`,
    async () => {
      let run = driver(~language, ())
      run.log(100.0, Input.action("8FD1", boss, None))->ignore
      run.log(200.0, addSphere("40000020", "96", "102.5", ~name, ()))->ignore
      run.log(1000.0, Input.action("95C3", boss, None))->ignore
      ["87.5", "92.5", "97.5", "107.5", "112.5"]->Array.forEachWithIndex(
        (y, ordinal) => {
          let index = Int.toFloat(ordinal)
          run.log(
            1100.0 +. index *. 50.0,
            addSphere("4000001" ++ Driver.text(index), "100", y, ~name, ()),
          )->ignore
        },
      )
      equal(run.tick(2099.0).alerts, [])
      let alert = at(run.tick(2100.0).alerts, 0)
      partial(alert, {"messageKey": "middleBack", "speechKey": "middleBack", "dueMs": 2100.0})
      let i18n = await ContentRuntime.createI18n(language, entry.catalogs)
      equal(translated(i18n, alert.messageKey, None), Some(text))
    },
  )
)

[
  ("en", "00020001", "frontCorner-coneNortheast", "Front Corner - NE Safe"),
  ("ko", "00200010", "frontCorner-coneNorthwest", "앞쪽 구석으로 - 왼쪽 위 안전"),
]->Array.forEach(((language, flags, key, text)) =>
  checkAsync(
    "valigarmanda-ex",
    `renders the cone and avalanche quadrant together in ${language}`,
    async () => {
      let run = driver(~language, ())
      let cone = Input.cast("8FC6", boss, None, None)
      equal(run.log(100.0, cone).alerts, [])
      run.log(200.0, `257 101:800375A9:${flags}:03:F3:0000`)->ignore
      let alerts = run.log(300.0, cone).alerts
      partial(alerts, [{"messageKey": key, "speechKey": key, "dueMs": 300.0, "durationMs": 7000.0}])
      equal(run.log(400.0, cone).alerts, [])
      let i18n = await ContentRuntime.createI18n(language, entry.catalogs)
      equal(translated(i18n, key, None), Some(text))
    },
  )
)

check(
  "valigarmanda-ex",
  "counts distinct ice waves and consumes late avalanche direction only on the second wave",
  () => {
    let run = driver()
    run.log(100.0, Input.cast("8FD1", boss, None, None))->ignore
    let first = addSphere("40000010", "95", "88", ())
    partial(run.log(200.0, first).alerts, [{"messageKey": "northeast"}])
    equal(run.log(300.0, first).alerts, [])
    equal(run.log(400.0, Input.action("8FC2", sphere, None)).alerts, [])
    run.log(500.0, "257 101:800375A9:00200010:03:F3:0000")->ignore
    partial(
      run.log(600.0, addSphere("40000011", "105", "88", ())).alerts,
      [{"messageKey": "northwest"}],
    )
    partial(
      run.log(700.0, Input.action("8FC2", sphere, None)).alerts,
      [{"messageKey": "avalancheLeft", "dueMs": 700.0}],
    )
    equal(run.log(800.0, Input.action("8FC2", sphere, None)).alerts, [])
  },
)

check(
  "valigarmanda-ex",
  "orders the Mountain Fire tank and wedge advice for an AoE action packet",
  () => {
    let run = driver()
    let aoe = Input.action("900C", boss, None)->String.replaceRegExp(/^21\|/, "22|")
    partial(
      run.log(100.0, aoe).alerts,
      [{"messageKey": "towerSwap", "severity": "info", "dueMs": 100.0, "durationMs": 30500.0}],
    )
    equal(run.tick(1099.0).alerts, [])
    partial(
      run.tick(1100.0).alerts,
      [{"messageKey": "middleWedge", "severity": "alert", "dueMs": 1100.0}],
    )
    partial(
      run.log(10000.0, Input.action("900D", boss, None)).alerts,
      [{"messageKey": "rightWedge", "dueMs": 10000.0}],
    )
    partial(
      run.log(15000.0, Input.action("9010", boss, None)).alerts,
      [{"messageKey": "leftWedge", "dueMs": 15000.0}],
    )
  },
)

check(
  "valigarmanda-ex",
  "retains the three Tulidisaster offsets and clears pending alerts on wipe",
  () => {
    let run = driver()
    run.log(100.0, Input.cast("9008", boss, None, None))->ignore
    equal(run.tick(5099.0).alerts, [])
    [5100.0, 13600.0, 21600.0]->Array.forEach(dueMs => {
      partial(run.tick(dueMs).alerts, [{"messageKey": "global.aoe", "dueMs": dueMs}])
    })
    run.log(22000.0, Input.cast("9008", boss, None, None))->ignore
    run.log(23000.0, wipe)->ignore
    equal(run.tick(44000.0).alerts, [])
  },
)

["EEA", "EE9"]->Array.forEach(effect =>
  check(
    "valigarmanda-ex",
    `keeps the group warning when the first ${effect} target loses the effect`,
    () => {
      let run = driver()
      run.log(100.0, Input.gain(effect, boss, other, Some("00"), Some(12.0)))->ignore
      run.log(200.0, Input.gain(effect, boss, player, Some("00"), Some(12.0)))->ignore
      run.log(
        300.0,
        `StatusRemove 1E:${effect}:Effect:0.00:40000001:Valigarmanda:10000002:Other:00:50000:50000`,
      )->ignore
      partial(run.tick(6100.0).alerts, [{"messageKey": "global.healerGroups", "dueMs": 6100.0}])
      equal(run.tick(6200.0).alerts, [])
    },
  )
)

check("valigarmanda-ex", "consumes the avalanche direction once per Spikesicle execution", () => {
  let run = driver()
  run.log(100.0, Input.cast("8FD1", boss, None, None))->ignore
  run.log(200.0, "257 101:800375A9:00200010:03:F3:0000")->ignore
  let (primary, secondary) = Input.twoTargetRows("8FF2", boss, "1234")
  run.log(300.0, secondary)->ignore
  run.log(310.0, primary)->ignore
  run.log(320.0, Input.action("8FD1", boss, None))->ignore
  partial(run.tick(5300.0).alerts, [{"messageKey": "avalancheLeft"}])
  equal(run.tick(5310.0).alerts, [])
})

[
  ("Storm cast", Input.cast("95C3", boss, None, None)),
  ("Storm recovery", Input.action("95C3", boss, None)),
  ("Wrath cast", Input.cast("9007", boss, None, None)),
  ("Wrath recovery", Input.action("9007", boss, None)),
]->Array.forEach(((name, boundary)) =>
  check("valigarmanda-ex", "retires pending ice guidance at " ++ name, () => {
    let run = driver()
    run.log(100.0, Input.cast("8FD1", boss, None, None))->ignore
    run.log(300.0, Input.action("8FF2", boss, None))->ignore
    run.log(5300.0, boundary)->ignore
    equal(run.tick(5300.0).alerts, [])
  })
)

check("valigarmanda-ex", "does not resolve storm spheres after Wrath begins", () => {
  let run = driver()
  run.log(100.0, Input.action("95C3", boss, None))->ignore
  run.log(500.0, addSphere("40000020", "96", "102.5", ()))->ignore
  run.log(1000.0, Input.cast("9007", boss, None, None))->ignore
  run.log(1100.0, Input.action("95C3", boss, None))->ignore
  equal(run.tick(1500.0).alerts, [])
})
