open EndwalkerDungeonScenario
@module("$project/tests/fixtures/cactbot/p5n.txt?raw") external source: string = "default"
@module("$project/src/content/encounters/06-ew/raids/p5n/timeline.kdl?raw")
external authored: string = "default"
let boss: Input.actor = {id: "40000001", name: "Proto-Carbuncle"}
let entry = registration("ew-raid-p5n")
let registration = entry
let enter = () => {
  let driver = createDriver(registration, "p5n", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "439", "elapsedMs": 0.0}))->ignore
  driver
}
let ray = (id, x, y) => {
  let castTime = id == "76EA" ? "9.700" : "3.700"
  `20|2026-11-27T00:00:00.0000000+00:00|40000002|Proto-Carbuncle|${id}|Topaz Ray|E0000000||${Driver.text(
      castTime,
    )}|${x}|${y}|0|0|0123456789abcdef`
}
[false, true]->Array.forEach(reverse =>
  checkAsync(
    "p5n",
    `combines both Topaz ray observations in either order (${Driver.text(reverse)})`,
    async () => {
      let driver = enter()
      let casts = [ray("76E7", "100", "107.5"), ray("76EA", "92.5", "100")]
      if reverse {
        casts->Array.reverse->ignore
      }
      casts->Array.forEachWithIndex(
        (cast, ordinal) => {
          let index = Int.toFloat(ordinal)
          driver.log(100.0 +. index *. 100.0, cast)->ignore
        },
      )
      let values = dict{"start": ContentRuntime.Text("NW"), "end": ContentRuntime.Text("SW")}
      partial(
        driver.alerts,
        [
          {
            "messageKey": "topazCluster",
            "speechKey": "topazCluster",
            "dueMs": 200.0,
            "durationMs": 7000.0,
            "values": values,
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
      equal(
        translatedMessage(i18n, "topazCluster", Some({language: "en", values})),
        Some("start at NW -> move to SW"),
      )
      equal(
        translatedMessage(i18n, "topazCluster", Some({language: "ko", values})),
        Some("북서쪽에서 시작 -> 남서쪽으로 이동"),
      )
      driver.log(300.0, Input.action("76E6", boss, None))->ignore
      equal(driver.log(400.0, ray("76E7", "100", "92.5")).alerts, [])
      equal(driver.log(500.0, ray("76EA", "", "100")).alerts, [])
      partial(
        driver.log(600.0, ray("76EA", "107.5", "100")).alerts,
        [{"messageKey": "topazCluster", "values": {"start": "SE", "end": "NE"}}],
      )
    },
  )
)

[false, true]->Array.forEach(missingRay =>
  check(
    "p5n",
    `keeps each Topaz Cluster independent (first ray missing: ${Driver.text(missingRay)})`,
    () => {
      let driver = enter()
      if !missingRay {
        driver.log(336500.0, ray("76E7", "100", "107.5"))->ignore
      }
      driver.log(336510.0, ray("76EA", "92.5", "100"))->ignore
      equal(driver.log(485000.0, ray("76E7", "100", "92.5")).alerts, [])
      partial(
        driver.log(485010.0, ray("76EA", "107.5", "100")).alerts,
        [{"messageKey": "topazCluster", "values": {"start": "SE", "end": "NE"}}],
      )
    },
  )
)

check(
  "p5n",
  "keeps stone evidence through reflected Searing Ray and expires it after nine seconds",
  () => {
    let driver = enter()
    let stone = Input.cast("76DF", boss, None, None)
    let resolve = Input.action("76DE", boss, None)
    driver.log(100.0, stone)->ignore
    equal(driver.log(200.0, resolve).alerts, [])
    driver.tick(9200.0)->ignore
    driver.log(10000.0, Input.cast("78EB", boss, None, None))->ignore
    driver.log(10100.0, stone)->ignore
    driver.log(10200.0, stone)->ignore
    let next = Input.action("76DE", boss, Some({targetIndex: 1.0, targetCount: 2.0}))
    equal(driver.log(10300.0, next).alerts, [])
    partial(
      driver.log(19299.0, Input.cast("76D8", boss, None, None)).alerts,
      [{"messageKey": "goFrontAvoid"}],
    )
    driver.tick(19300.0)->ignore
    partial(
      driver.log(19400.0, Input.cast("76D8", boss, None, None)).alerts,
      [{"messageKey": "global.goFront"}],
    )
  },
)

check("p5n", "preserves the opening and confirmed Topaz Cluster repeat from the source", () => {
  let document = readDocument(authored)
  let parsed = TimelineSourceParity.parse({path: "p5n.txt", source})
  equal(parsed.diagnostics, [])
  let opening = document.phases->Array.get(0)
  let rotation = document.phases->Array.get(1)
  if opening == None || rotation == None {
    JsError.throwWithMessage("Expected an opening and a rotation")
  }
  let rows =
    parsed.rows
    ->Array.filter(row => row.kind == "event")
    ->Array.filter(row =>
      row.jump->Option.map(jump => jump.TimelineSourceParity.target) != Some(Replay.raw(0.0))
    )
  scheduleMatches(rows->Array.filter(({atMs}) => atMs < 340200.0), opening, 0.0)->ignore
  scheduleMatches(
    rows
    ->Array.filter(({atMs}) => atMs >= 340200.0)
    ->Array.flatMap(row =>
      row.atMs == 340200.0 || row.jump != None ? [{...row, signal: None}] : [row]
    ),
    rotation,
    340200.0,
  )->ignore
  equal(
    rows
    ->Array.find(({atMs}) => atMs == 488700.0)
    ->Option.flatMap(row => row.TimelineSourceParity.jump),
    Some({"kind": "jump", "target": 340200.0}),
  )
  equal(
    rotation
    ->Option.getOrThrow
    ->(phase => phase.TimelineScopes.enter)
    ->Array.map(TimelineSourceParity.authoredSignal),
    [
      {
        "kind": "Ability",
        "fields": {"id": ["76E6"], "source": ["Proto-Carbuncle"]},
        "atMs": 340200.0,
        "beforeMs": 5000.0,
        "afterMs": 5000.0,
      },
      {
        "kind": "Ability",
        "fields": {"id": ["76E6"], "source": ["Proto-Carbuncle"]},
        "atMs": 148500.0,
        "beforeMs": 5000.0,
        "afterMs": 5000.0,
      },
    ],
  )
  let pull = TimelineReplay.advance(
    createTimeline(document),
    0.0,
    Some("InCombat"),
    Some(dict{"inGameCombat": "1", "isGameEntering": "1"}),
  )
  let repeat = TimelineReplay.advance(
    pull,
    490000.0,
    Some("Ability"),
    Some(dict{"id": "76E6", "source": "Proto-Carbuncle"}),
  )
  contains(
    TimelineRuntime.project(repeat, {horizonMs: 30000.0, maxRows: 10.0}).rows,
    someObject({"eventId": "fight/rotation/searing-ray-3681", "remainingMs": 27900.0}),
  )
  equal(
    TimelineRuntime.project(
      TimelineReplay.advance(pull, 490000.0, None, None),
      {horizonMs: 30000.0, maxRows: 10.0},
    ).rows,
    [],
  )
})
