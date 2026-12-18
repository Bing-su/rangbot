open EndwalkerDungeonScenario
@module("$project/tests/fixtures/cactbot/p10n.txt?raw") external source: string = "default"
@module("$project/src/content/encounters/06-ew/raids/p10n/timeline.kdl?raw")
external authored: string = "default"
let entry = registration("ew-raid-p10n")
let registration = entry
check("p10n", "aggregates Silkspit markers for 500 ms and then clears the assignment", () => {
  let driver = createDriver(registration, "p10n", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "47D", "elapsedMs": 0.0}))->ignore
  driver.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  let other = "TargetIcon 1B:10000002:Other:0000:0000:01CE:0000:0000:0000"
  let self = "TargetIcon 1B:10000001:Player:0000:0000:01CE:0000:0000:0000"
  driver.log(100.0, other)->ignore
  driver.log(200.0, self)->ignore
  equal(driver.tick(599.0).alerts, [])
  partial(
    driver.tick(600.0).alerts,
    [{"messageKey": "silkspitSpread", "severity": "alert", "dueMs": 600.0}],
  )
  equal(driver.tick(700.0).alerts, [])
  driver.log(2000.0, other)->ignore
  partial(
    driver.tick(2500.0).alerts,
    [{"messageKey": "avoidMarkedPlayers", "severity": "info", "dueMs": 2500.0}],
  )
})

[
  ("en", "Pandæmonium", 21.0, "soakTower", "alert"),
  ("ko", "판데모니움", 24.0, "avoidTowers", "info"),
]->Array.forEach(((language, name, job, messageKey, severity)) =>
  check("p10n", `matches ${language} boss text and warns for role ${name}`, () => {
    let driver = createDriver(registration, "p10n", Some(language), None)
    driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "47D", "elapsedMs": 0.0}))->ignore
    driver.next(
      Driver.wire({
        "kind": "playerSnapshot",
        "playerId": "10000001",
        "playerName": "Player",
        "job": job,
        "elapsedMs": 1.0,
      }),
    )->ignore
    let boss: Input.actor = {id: "40000001", name}
    partial(
      driver.log(100.0, Input.cast("8272", boss, None, None)).alerts,
      [{"messageKey": messageKey, "severity": severity}],
    )
    partial(
      driver.log(200.0, Input.cast("825D", boss, None, None)).alerts,
      [{"messageKey": "global.getTowers", "durationMs": 5000.0}],
    )
  })
)

checkAsync("p10n", "gives a neutral Wicked Step warning before the role is known", async () => {
  let driver = createDriver(registration, "p10n", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "47D", "elapsedMs": 0.0}))->ignore
  driver.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  let {alerts} = driver.log(
    100.0,
    Input.cast("8272", {id: "40000001", name: "Pandæmonium"}, None, None),
  )
  partial(alerts, [{"messageKey": "watchTowers", "speechKey": "watchTowers", "severity": "info"}])
  let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
  equal(translatedMessage(i18n, "watchTowers", Some({language: "en"})), Some("Watch the towers"))
  equal(
    translatedMessage(i18n, "watchTowers", Some({language: "ko"})),
    Some("기둥 위치 확인"),
  )
})

check(
  "p10n",
  "preserves schedules with literal Unicode matching and repeats at observed Pillars",
  () => {
    let document = readDocument(authored)
    let parsed = TimelineSourceParity.parse({path: "p10n.txt", source})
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
      ->Array.flatMap(row => {
        switch row.signal {
        | Some(signal) if signal.fields->Dict.get("source") == Some(["Pand\\u00e6monium"]) =>
          let fields = signal.fields->Dict.toArray->Dict.fromArray
          fields->Dict.set("source", ["Pandæmonium"])
          [{...row, signal: Some({...signal, fields})}]
        | _ => [row]
        }
      })
    scheduleMatches(rows->Array.filter(({atMs}) => atMs < 339500.0), opening, 0.0)->ignore
    scheduleMatches(
      rows
      ->Array.filter(({atMs}) => atMs >= 339500.0)
      ->Array.flatMap(row =>
        row.atMs == 339500.0 || row.jump != None ? [{...row, signal: None}] : [row]
      ),
      rotation,
      339500.0,
    )->ignore
    equal(
      rows
      ->Array.find(({atMs}) => atMs == 485000.0)
      ->Option.flatMap(row => row.TimelineSourceParity.jump),
      Some({"kind": "jump", "target": 339500.0}),
    )
    let begun = TimelineReplay.advance(
      createTimeline(document),
      0.0,
      Some("InCombat"),
      Some(dict{"inGameCombat": "1", "isGameEntering": "1"}),
    )
    let repeat = TimelineReplay.advance(
      begun,
      489000.0,
      Some("Ability"),
      Some(dict{"source": "Pandæmonium", "id": "825D"}),
    )
    contains(
      TimelineRuntime.project(repeat, {horizonMs: 60000.0, maxRows: 30.0}).rows,
      someObject({"eventId": "fight/rotation/silkspit-marked-3920", "remainingMs": 52500.0}),
    )
  },
)

check(
  "p10n",
  "names the Meltdown primary once and ignores a previous stack's delayed primary",
  () => {
    let driver = createDriver(registration, "p10n", None, None)
    driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "47D", "elapsedMs": 0.0}))->ignore
    driver.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
    let row = (actionSequence, targetIndex) =>
      Input.action(
        "87A2",
        {id: "40000001", name: "Pandæmonium"},
        Some({
          actionSequence,
          targetIndex,
          targetCount: 2.0,
          target: {id: "10000001", name: "Player"},
        }),
      )
    equal(driver.log(100.0, row("A1", 1.0)).alerts, [])
    equal(driver.log(200.0, row("A2", 1.0)).alerts, [])
    equal(driver.log(210.0, row("A1", 0.0)).alerts, [])
    partial(driver.log(220.0, row("A2", 0.0)).alerts, [{"messageKey": "global.stackOnYou"}])
    equal(driver.log(230.0, row("A2", 0.0)).alerts, [])
    partial(driver.log(300.0, row("A3", 0.0)).alerts, [{"messageKey": "global.stackOnYou"}])
  },
)
