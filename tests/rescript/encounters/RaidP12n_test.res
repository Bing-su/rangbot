open EndwalkerDungeonScenario
@module("$project/tests/fixtures/cactbot/p12n.txt?raw") external source: string = "default"
@module("$project/src/content/encounters/06-ew/raids/p12n/timeline.kdl?raw")
external authored: string = "default"
let entry = registration("ew-raid-p12n")
let registration = entry
let boss: Input.actor = {id: "40000001", name: "Athena"}
let document = readDocument(authored)
let combat = dict{"inGameCombat": "1", "isGameEntering": "1"}
let enter = () => {
  let driver = createDriver(registration, "p12n", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "481", "elapsedMs": 0.0}))->ignore
  driver
}
let marker = id => {
  `TargetIcon 1B:40000001:Athena:0000:0000:${id}:0000:0000:0000`
}
checkAsync(
  "p12n",
  "reads the three wing slots, calls their safe flanks and clears them on the next sequence",
  async () => {
    let driver = enter()
    driver.log(100.0, Input.cast("82C2", boss, None, None))->ignore
    partial(
      driver.log(200.0, marker("01A5")).alerts,
      [{"messageKey": "rightFlank", "dueMs": 200.0, "durationMs": 7000.0}],
    )
    let middle = driver.log(300.0, marker("01A8"))
    let duplicate = driver.log(310.0, marker("01A8"))
    equal([middle.alerts, duplicate.alerts], [[], []])
    let {alerts} = driver.log(400.0, marker("01B1"))
    let values = dict{
      "first": ContentRuntime.Text("right"),
      "second": ContentRuntime.Text("left"),
      "third": ContentRuntime.Text("right"),
    }
    partial(
      alerts,
      [
        {
          "messageKey": "threeWings",
          "speechKey": "threeWings",
          "durationMs": 5500.0,
          "values": values,
        },
      ],
    )
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(
      translatedMessage(i18n, "threeWings", Some({language: "en", values})),
      Some("Right => Left => Right"),
    )
    equal(
      translatedMessage(i18n, "threeWings", Some({language: "ko", values})),
      Some("오른쪽 => 왼쪽 => 오른쪽"),
    )
    partial(
      driver.log(500.0, Input.action("82C2", boss, None)).alerts,
      [{"messageKey": "leftFlank"}],
    )
    partial(
      driver.log(600.0, Input.action("82C3", boss, None)).alerts,
      [{"messageKey": "rightFlank"}],
    )
    driver.log(10000.0, Input.cast("82C1", boss, None, None))->ignore
    driver.log(10100.0, marker("01A6"))->ignore
    equal(driver.log(10200.0, Input.action("82C1", boss, None)).alerts, [])
  },
)

check(
  "p12n",
  "follows area hits once and accepts new wing markers after the final hit without a new cast",
  () => {
    let driver = enter()
    let hit = (atMs, id, ~targetIndex=0.0, ()) =>
      driver.log(atMs, Input.action(id, boss, Some({targetIndex, targetCount: 2.0})))
    driver.log(100.0, Input.cast("82C2", boss, None, None))->ignore
    driver.log(200.0, marker("01A5"))->ignore
    driver.log(300.0, marker("01A8"))->ignore
    driver.log(400.0, marker("01B1"))->ignore
    partial(hit(500.0, "82C2", ()).alerts, [{"messageKey": "leftFlank"}])
    equal(hit(501.0, "82C2", ~targetIndex=1.0, ()).alerts, [])
    partial(hit(3000.0, "82C3", ()).alerts, [{"messageKey": "rightFlank"}])
    hit(5500.0, "82C6", ())->ignore
    partial(driver.log(20000.0, marker("01A6")).alerts, [{"messageKey": "leftFlank"}])
    driver.log(20100.0, marker("01A7"))->ignore
    partial(
      driver.log(20200.0, marker("01B2")).alerts,
      [
        {
          "messageKey": "threeWings",
          "values": {"first": "left", "second": "right", "third": "left"},
        },
      ],
    )
    partial(hit(21000.0, "82C1", ()).alerts, [{"messageKey": "rightFlank"}])
    partial(hit(23500.0, "82C4", ()).alerts, [{"messageKey": "leftFlank"}])
  },
)

check("p12n", "retains the opening Superchain orders and alternates the final orders", () => {
  let driver = enter()
  driver.log(0.0, "260|2026-11-27T00:00:00Z|0|0|0|0|0123456789abcdef")->ignore
  driver.log(1.0, "260|2026-11-27T00:00:00Z|0|1|0|1|0123456789abcdef")->ignore
  let cast = Input.cast("82BC", boss, None, Some({castTimeSeconds: 5.0}))
  partial(driver.log(99601.0, cast).alerts, [{"messageKey": "followDonut"}])
  driver.log(104601.0, Input.action("82BC", boss, None))->ignore
  driver.log(119801.0, Input.action("82BD", boss, None))->ignore
  partial(driver.log(125801.0, cast).alerts, [{"messageKey": "shortThenLongDonuts"}])
  driver.log(300001.0, Input.cast("82D1", boss, None, None))->ignore
  let actual =
    [332401.0, 409701.0, 498701.0, 576001.0]->Array.flatMap(time =>
      driver.log(time, cast).alerts->Array.map(({messageKey}) => messageKey)
    )
  equal(
    actual,
    ["followDonutAvoidCleave", "avoidSpheres", "followDonutAvoidCleave", "avoidSpheres"],
  )
})

check("p12n", "uses the corrected opening clock for both Superchain orders", () => {
  let driver = enter()
  driver.log(0.0, "260|2026-11-27T00:00:00Z|0|0|0|0|0123456789abcdef")->ignore
  driver.log(1.0, "260|2026-11-27T00:00:00Z|0|1|0|1|0123456789abcdef")->ignore
  driver.log(20101.0, Input.cast("82D9", boss, None, Some({castTimeSeconds: 5.0})))->ignore
  driver.log(25101.0, Input.action("82D9", boss, None))->ignore
  driver.log(105601.0, Input.action("82D5", boss, None))->ignore
  let cast = Input.cast("82BC", boss, None, Some({castTimeSeconds: 5.0}))
  partial(driver.log(112701.0, cast).alerts, [{"messageKey": "followDonut", "dueMs": 112701.0}])
  driver.log(117701.0, Input.action("82BC", boss, None))->ignore
  driver.log(132901.0, Input.action("82BD", boss, None))->ignore
  partial(
    driver.log(138901.0, cast).alerts,
    [{"messageKey": "shortThenLongDonuts", "dueMs": 138901.0}],
  )
})

[false, true]->Array.forEach(missingCast =>
  check(
    "p12n",
    `counts the first final Superchain impact once (cast missing: ${Driver.text(missingCast)})`,
    () => {
      let driver = enter()
      let cast = Input.cast("82BC", boss, None, Some({castTimeSeconds: 5.0}))
      driver.log(300000.0, Input.cast("82D1", boss, None, None))->ignore
      driver.log(310800.0, Input.cast("82D2", boss, None, None))->ignore
      if !missingCast {
        driver.log(332400.0, cast)->ignore
      }
      let impact = Input.action("82BC", boss, Some({actionSequence: "77"}))
      let areaRow = Input.action(
        "82BC",
        boss,
        Some({actionSequence: "77", targetIndex: 1.0, targetCount: 2.0}),
      )
      equal(driver.log(337400.0, impact).alerts, [])
      equal(driver.log(337401.0, areaRow).alerts, [])
      driver.log(350500.0, Input.action("82BD", boss, None))->ignore
      partial(
        driver.log(409700.0, cast).alerts,
        [{"messageKey": "avoidSpheres", "dueMs": 409700.0}],
      )
    },
  )
)

check(
  "p12n",
  "keeps the final Superchain order when an earlier impact target row arrives late",
  () => {
    let driver = enter()
    let cast = Input.cast("82BC", boss, None, Some({castTimeSeconds: 5.0}))
    driver.log(300000.0, Input.cast("82D1", boss, None, None))->ignore
    driver.log(310800.0, Input.cast("82D2", boss, None, None))->ignore
    partial(driver.log(332400.0, cast).alerts, [{"messageKey": "followDonutAvoidCleave"}])
    driver.log(337400.0, Input.action("82BC", boss, Some({actionSequence: "1A"})))->ignore
    partial(driver.log(409700.0, cast).alerts, [{"messageKey": "avoidSpheres"}])
    driver.log(414700.0, Input.action("82BC", boss, Some({actionSequence: "1B"})))->ignore
    driver.log(
      414701.0,
      Input.action(
        "82BC",
        boss,
        Some({actionSequence: "001a", targetIndex: 1.0, targetCount: 8.0}),
      ),
    )->ignore
    partial(
      driver.log(498700.0, cast).alerts,
      [{"messageKey": "followDonutAvoidCleave", "dueMs": 498700.0}],
    )
  },
)

[
  ("first impact only", Some("82BC"), 104601.0),
  ("Burst only", Some("82BD"), 119801.0),
  ("entire first group missing", None, 0.0),
]->Array.forEach(((_name, action, atMs)) =>
  check("p12n", `identifies the second opening Superchain with ${_name}`, () => {
    let driver = enter()
    driver.log(0.0, "260|2026-11-27T00:00:00Z|0|0|0|0|0123456789abcdef")->ignore
    driver.log(1.0, "260|2026-11-27T00:00:00Z|0|1|0|1|0123456789abcdef")->ignore
    action->Option.forEach(id => driver.log(atMs, Input.action(id, boss, None))->ignore)
    let cast = Input.cast("82BC", boss, None, Some({castTimeSeconds: 5.0}))
    driver.log(130801.0, cast)->ignore
    partial(driver.alerts, [{"messageKey": "shortThenLongDonuts"}])
    driver.log(135801.0, Input.action("82BC", boss, None))->ignore
    partial(driver.log(332401.0, cast).alerts, [{"messageKey": "followDonutAvoidCleave"}])
  })
)

check(
  "p12n",
  "withholds Superchain directions when joining an already-active pull without an anchor",
  () => {
    let driver = enter()
    driver.log(100.0, "260|2026-11-27T00:00:00Z|0|1|0|1|0123456789abcdef")->ignore
    let cast = Input.cast("82BC", boss, None, Some({castTimeSeconds: 5.0}))
    equal(driver.log(1000.0, cast).alerts, [])
    equal(driver.log(1500.0, Input.action("82BC", boss, None)).alerts, [])
    equal(driver.log(2000.0, cast).alerts, [])
    driver.log(3000.0, Input.cast("82D2", boss, None, None))->ignore
    partial(driver.log(4000.0, cast).alerts, [{"messageKey": "followDonutAvoidCleave"}])
    partial(driver.log(5000.0, cast).alerts, [{"messageKey": "avoidSpheres"}])
    driver.log(6000.0, "260|2026-11-27T00:00:00Z|0|0|0|1|0123456789abcdef")->ignore
    driver.log(7000.0, "260|2026-11-27T00:00:00Z|0|1|0|1|0123456789abcdef")->ignore
    partial(driver.log(106600.0, cast).alerts, [{"messageKey": "followDonut"}])
  },
)

["82D1", "82D2"]->Array.forEach(id =>
  check("p12n", `recovers the final Superchain count from ${id}`, () => {
    let driver = enter()
    driver.log(100.0, Input.cast(id, boss, None, None))->ignore
    partial(
      driver.log(1000.0, Input.cast("82BC", boss, None, None)).alerts,
      [{"messageKey": "followDonutAvoidCleave"}],
    )
  })
)

[
  ("fight/opening", 0.0, 500000.0),
  ("fight/reentry", 500000.0, 537400.0),
  ("fight/rotation", 537400.0, Float.Constants.positiveInfinity),
]->Array.forEach(((id, origin, end)) =>
  check("p12n", `preserves the schedule for ${id} with local timestamps`, () => {
    let parsed = TimelineSourceParity.parseEvents("p12n.txt", source)
    equal(parsed.diagnostics, [])
    let step = document.phases->Array.find(phase => phase.id == id)
    if step == None {
      JsError.throwWithMessage(`Missing P12N step ${id}`)
    }
    let rows =
      parsed.rows
      ->Array.filter(
        row =>
          row.atMs >= origin &&
          row.atMs < end &&
          row.jump->Option.map(jump => jump.TimelineParser.target) !=
            Some(TimelineParser.Time(0.0)),
      )
      ->Array.flatMap(
        row => {
          if row.atMs == 500000.0 {
            []
          } else if row.atMs == 537400.0 || row.jump != None {
            [{...row, signal: None}]
          } else {
            [row]
          }
        },
      )
    scheduleMatches(rows, step, origin)->ignore
  })
)

check(
  "p12n",
  "enters the final phase only from its observed casts and repeats only on observed Superchain",
  () => {
    let idle = createTimeline(document)
    let pull = TimelineReplay.advance(idle, 0.0, Some("InCombat"), Some(combat))
    equal(
      TimelineReplay.advance(pull, 500000.0, None, None).TimelineState.phaseId,
      Some("fight/opening"),
    )
    let palladion = TimelineReplay.advance(
      pull,
      310000.0,
      Some("StartsUsing"),
      Some(dict{"id": "82D1", "source": boss.name}),
    )
    equal(palladion.TimelineState.phaseId, Some("fight/reentry"))
    let repeat = TimelineReplay.advance(
      palladion,
      514000.0,
      Some("Ability"),
      Some(dict{"id": "82BC", "source": boss.name}),
    )
    contains(
      TimelineRuntime.project(repeat, {horizonMs: 15000.0, maxRows: 10.0}).rows,
      someObject({"eventId": "fight/rotation/superchain-burst-5505", "remainingMs": 13100.0}),
    )
    let ultima = TimelineReplay.advance(
      idle,
      500000.0,
      Some("StartsUsing"),
      Some(dict{"id": "82D2", "source": boss.name}),
    )
    equal(
      TimelineRuntime.project(ultima, {horizonMs: 8000.0, maxRows: 10.0}).rows,
      [someObject({"eventId": "fight/reentry/theos-s-ultima-5178", "remainingMs": 7000.0})],
    )
  },
)

check("p12n", "missing the first wing never shifts the remaining marker slots", () => {
  let run = enter()
  run.log(100.0, Input.cast("82C1", boss, None, None))->ignore
  equal(run.log(200.0, marker("01B1")).alerts, [])
  equal(run.log(300.0, marker("01A8")).alerts, [])
  partial(run.log(500.0, Input.action("82C1", boss, None)).alerts, [{"messageKey": "leftFlank"}])
  partial(run.log(3000.0, Input.action("82C3", boss, None)).alerts, [{"messageKey": "rightFlank"}])
})
