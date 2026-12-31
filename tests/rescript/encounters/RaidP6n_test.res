open EndwalkerDungeonScenario
@module("$project/tests/fixtures/cactbot/p6n.txt?raw") external source: string = "default"
@module("$project/src/content/encounters/06-ew/raids/p6n/timeline.kdl?raw")
external authored: string = "default"
let boss: Input.actor = {id: "40000001", name: "Hegemone"}
let player: Input.actor = {id: "10000001", name: "Player"}
let entry = registration("ew-raid-p6n")
let registration = entry
let enter = () => {
  let driver = createDriver(registration, "p6n", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "43B", "elapsedMs": 0.0}))->ignore
  driver.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  driver
}
check(
  "p6n",
  "waits for both Synergy markers and discards the prior assignment before the next pair",
  () => {
    let driver = enter()
    let markerOnOther = "TargetIcon 1B:10000002:Other:0000:0000:0157:0000:0000:0000"
    let markerOnSelf = "TargetIcon 1B:10000001:Player:0000:0000:0157:0000:0000:0000"
    equal(driver.log(100.0, markerOnOther).alerts, [])
    equal(driver.log(200.0, markerOnSelf).alerts, [])
    equal(driver.tick(399.0).alerts, [])
    partial(driver.tick(400.0).alerts, [{"messageKey": "global.tankCleave", "dueMs": 400.0}])
    equal(driver.tick(500.0).alerts, [])
    driver.log(5150.0, markerOnSelf)->ignore
    partial(driver.tick(5450.0).alerts, [{"messageKey": "global.tankCleave", "dueMs": 5450.0}])
    driver.log(10200.0, markerOnOther)->ignore
    partial(
      driver.tick(10500.0).alerts,
      [{"messageKey": "global.avoidTankCleave", "dueMs": 10500.0}],
    )
  },
)

[
  (15.0, "shortParasite", "Short parasite on YOU", "짧은 기생 디버프 대상자"),
  (15.01, "longParasite", "Long parasite on YOU", "긴 기생 디버프 대상자"),
]->Array.forEach(((seconds, key, en, ko)) =>
  checkAsync(
    "p6n",
    `announces a ${Driver.text(seconds)}s parasite, then warns six seconds before expiry`,
    async () => {
      let driver = enter()
      let onset = 100.0
      let dueMs = onset +. Math.round(seconds *. 1000.0) -. 6000.0
      partial(
        driver.log(onset, Input.gain("CF2", boss, player, Some("00"), Some(seconds))).alerts,
        [{"messageKey": key, "speechKey": key, "dueMs": onset, "severity": "info"}],
      )
      equal(driver.tick(dueMs -. 1.0).alerts, [])
      partial(
        driver.tick(dueMs).alerts,
        [
          {
            "messageKey": "faceOutside",
            "speechKey": "faceOutside",
            "dueMs": dueMs,
            "severity": "alert",
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
      equal(translatedMessage(i18n, key, Some({language: "en"})), Some(en))
      equal(translatedMessage(i18n, key, Some({language: "ko"})), Some(ko))
    },
  )
)

check(
  "p6n",
  "preserves the source schedule and observes the later raidwide before repeating",
  () => {
    let document = readDocument(authored)
    let parsed = TimelineSourceParity.parseEvents("p6n.txt", source)
    equal(parsed.diagnostics, [])
    let opening = document.phases->Array.get(0)
    let rotation = document.phases->Array.get(1)
    if opening == None || rotation == None {
      JsError.throwWithMessage("Expected an opening and a rotation")
    }
    let rows =
      parsed.rows->Array.filter(row =>
        row.jump->Option.map(jump => jump.TimelineParser.target) != Some(TimelineParser.Time(0.0))
      )
    scheduleMatches(rows->Array.filter(({atMs}) => atMs < 360200.0), opening, 0.0)->ignore
    scheduleMatches(
      rows
      ->Array.filter(({atMs}) => atMs >= 360200.0)
      ->Array.flatMap(row =>
        row.atMs == 360200.0 || row.jump != None ? [{...row, signal: None}] : [row]
      ),
      rotation,
      360200.0,
    )->ignore
    equal(
      rows
      ->Array.find(({atMs}) => atMs == 543900.0)
      ->Option.flatMap(row => row.TimelineSourceParity.jump),
      Some({"kind": "jump", "target": 360200.0}),
    )
    equal(
      rotation
      ->Option.getOrThrow
      ->(phase => phase.TimelineScopes.enter)
      ->Array.map(TimelineSourceParity.authoredSignal),
      [
        {
          "kind": "Ability",
          "fields": {"id": ["784E"], "source": ["Hegemone"]},
          "atMs": 360200.0,
          "beforeMs": 2500.0,
          "afterMs": 2500.0,
        },
        {
          "kind": "Ability",
          "fields": {"id": ["784E"], "source": ["Hegemone"]},
          "atMs": 183700.0,
          "beforeMs": 50000.0,
          "afterMs": 50000.0,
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
      546000.0,
      Some("Ability"),
      Some(dict{"id": "784E", "source": "Hegemone"}),
    )
    let options: TimelineUpcoming.options = {horizonMs: 18000.0, maxRows: 10.0}
    contains(
      TimelineRuntime.project(repeat, options).rows,
      someObject({"eventId": "fight/rotation/transmission-3720", "remainingMs": 11800.0}),
    )
    contains(
      TimelineRuntime.project(TimelineReplay.advance(pull, 546000.0, None, None), options).rows,
      someObject({"eventId": "fight/rotation/transmission-5557", "remainingMs": 9700.0}),
    )
  },
)

check("p6n", "Synergy collects at the deadline and starts fresh at suppression expiry", () => {
  let fight = enter()
  let other = "TargetIcon 1B:10000002:Other:0000:0000:0157:0000:0000:0000"
  let self = "TargetIcon 1B:10000001:Player:0000:0000:0157:0000:0000:0000"
  fight.log(100.0, other)->ignore
  equal(fight.log(400.0, self).alerts, [])
  partial(fight.tick(400.0).alerts, [{"messageKey": "global.tankCleave"}])
  equal(fight.log(5099.0, self).alerts, [])
  fight.log(5100.0, other)->ignore
  partial(fight.tick(5400.0).alerts, [{"messageKey": "global.avoidTankCleave"}])
})
