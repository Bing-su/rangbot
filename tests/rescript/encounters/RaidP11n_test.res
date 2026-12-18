open EndwalkerDungeonScenario
@module("$project/tests/fixtures/cactbot/p11n.txt?raw") external source: string = "default"
@module("$project/src/content/encounters/06-ew/raids/p11n/timeline.kdl?raw")
external authored: string = "default"
let entry = registration("ew-raid-p11n")
let registration = entry
let enter = () => {
  let driver = createDriver(registration, "p11n", Some("ko"), None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "47F", "elapsedMs": 0.0}))->ignore
  driver.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  driver
}
check("p11n", "reports both Dike assignments after 500 ms and resets for the next pair", () => {
  let driver = enter()
  let other = "TargetIcon 1B:10000002:Other:0000:0000:00DA:0000:0000:0000"
  let self = "TargetIcon 1B:10000001:Player:0000:0000:00DA:0000:0000:0000"
  driver.log(100.0, other)->ignore
  driver.log(200.0, self)->ignore
  equal(driver.tick(599.0).alerts, [])
  partial(
    driver.tick(600.0).alerts,
    [{"messageKey": "global.tankBusterOnYou", "severity": "info", "dueMs": 600.0}],
  )
  equal(driver.log(700.0, self).alerts, [])
  driver.log(12000.0, other)->ignore
  partial(driver.tick(12500.0).alerts, [{"messageKey": "tankBusters", "dueMs": 12500.0}])
})

check("p11n", "distinguishes the boss and its double in Korean", () => {
  let driver = enter()
  equal(
    driver.log(100.0, Input.cast("81D7", {id: "40000001", name: "테미스"}, None, None)).alerts,
    [],
  )
  partial(
    driver.log(
      200.0,
      Input.cast("81D7", {id: "40000002", name: "테미스의 환영"}, None, None),
    ).alerts,
    [{"messageKey": "lineThenInOnDark", "severity": "info"}],
  )
})

check("p11n", "retains the source windows and repeats on the later center signal", () => {
  let document = readDocument(authored)
  let parsed = TimelineSourceParity.parse({path: "p11n.txt", source})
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
  scheduleMatches(rows->Array.filter(({atMs}) => atMs < 391400.0), opening, 0.0)->ignore
  scheduleMatches(
    rows
    ->Array.filter(({atMs}) => atMs >= 391400.0)
    ->Array.flatMap(row =>
      row.atMs == 391400.0 || row.jump != None ? [{...row, signal: None}] : [row]
    ),
    rotation,
    391400.0,
  )->ignore
  equal(
    rows
    ->Array.find(({atMs}) => atMs == 599600.0)
    ->Option.flatMap(row => row.TimelineSourceParity.jump),
    Some({"kind": "jump", "target": 391400.0}),
  )
  equal(
    rotation
    ->Option.getOrThrow
    ->(phase => phase.TimelineScopes.enter)
    ->Array.map(TimelineSourceParity.authoredSignal),
    [
      {
        "kind": "Ability",
        "fields": {"id": ["8235"], "source": ["Themis"]},
        "atMs": 391400.0,
        "beforeMs": 15000.0,
        "afterMs": 15000.0,
      },
      {
        "kind": "Ability",
        "fields": {"id": ["8235"], "source": ["Themis"]},
        "atMs": 208200.0,
        "beforeMs": 30000.0,
        "afterMs": 30000.0,
      },
    ],
  )
  let begun = TimelineReplay.advance(
    createTimeline(document),
    0.0,
    Some("InCombat"),
    Some(dict{"inGameCombat": "1", "isGameEntering": "1"}),
  )
  let repeat = TimelineReplay.advance(
    begun,
    604000.0,
    Some("Ability"),
    Some(dict{"source": "Themis", "id": "8235"}),
  )
  contains(
    TimelineRuntime.project(repeat, {horizonMs: 6000.0, maxRows: 10.0}).rows,
    someObject({"eventId": "fight/rotation/dineis-cast-3964", "remainingMs": 5000.0}),
  )
})
