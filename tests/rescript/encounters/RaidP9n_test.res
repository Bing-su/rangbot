open EndwalkerDungeonScenario
@module("$project/tests/fixtures/cactbot/p9n.txt?raw") external source: string = "default"
@module("$project/src/content/encounters/06-ew/raids/p9n/timeline.kdl?raw")
external authored: string = "default"
let boss: Input.actor = {id: "40000001", name: "Kokytos"}
let entry = registration("ew-raid-p9n")
let registration = entry
let document = readDocument(authored)
checkAsync("p9n", "tells players to move away from Comet Burst", async () => {
  let driver = createDriver(registration, "p9n", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "47B", "elapsedMs": 0.0}))->ignore
  let comet: Input.actor = {id: "40000002", name: "Comet"}
  let {alerts} = driver.log(100.0, Input.cast("8136", comet, None, None))
  partial(
    alerts,
    [{"messageKey": "global.moveAway", "speechKey": "global.moveAway", "severity": "info"}],
  )
  let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
  equal(translatedMessage(i18n, "global.moveAway", Some({language: "en"})), Some("Move away!"))
  equal(translatedMessage(i18n, "global.moveAway", Some({language: "ko"})), Some("멀어지기!"))
})

[
  ("8148", "Get Behind and Under", "보스 뒤 그리고 안으로"),
  ("814A", "Go Front and Under", "보스 앞 그리고 안으로"),
  ("8147", "Get Behind and Out", "보스 뒤 바깥쪽으로"),
  ("8149", "Go Front and Out", "보스 앞 바깥쪽으로"),
]->Array.forEach(((id, en, ko)) =>
  checkAsync("p9n", `renders the safe Roundhouse position for ${id}`, async () => {
    let driver = createDriver(registration, "p9n", None, None)
    driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "47B", "elapsedMs": 0.0}))->ignore
    let {alerts} = driver.log(100.0, Input.cast(id, boss, None, None))
    equal(alerts->Array.length, 1)
    let alert = EncounterScenario.at(alerts, 0)
    equal(alert.dueMs, 100.0)
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    [("en", en), ("ko", ko)]->Array.forEach(
      ((language, text)) => {
        [Some(alert.messageKey), alert.speechKey]->Array.forEach(
          key => {
            equal(key->Option.isSome, true)
            equal(
              translatedMessage(i18n, key->Option.getOr(""), Some({language: language})),
              Some(text),
            )
          },
        )
      },
    )
  })
)

check("p9n", "retains both mage blocks, source syncs and the conditional repeat", () => {
  let parsed = TimelineSourceParity.parse({path: "p9n.txt", source})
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
  scheduleMatches(rows->Array.filter(({atMs}) => atMs < 304300.0), opening, 0.0)->ignore
  scheduleMatches(
    rows
    ->Array.filter(({atMs}) => atMs >= 304300.0)
    ->Array.flatMap(row =>
      row.atMs == 304300.0 || row.jump != None ? [{...row, signal: None}] : [row]
    ),
    rotation,
    304300.0,
  )->ignore
  equal(
    rows
    ->Array.find(({atMs}) => atMs == 549800.0)
    ->Option.flatMap(row => row.TimelineSourceParity.jump),
    Some({"kind": "jump", "target": 304300.0}),
  )
  let begun = TimelineReplay.advance(
    createTimeline(document),
    0.0,
    Some("InCombat"),
    Some(dict{"inGameCombat": "1", "isGameEntering": "1"}),
  )
  let repeat = TimelineReplay.advance(
    begun,
    550000.0,
    Some("Ability"),
    Some(dict{"source": boss.name, "id": "8118"}),
  )
  contains(
    TimelineRuntime.project(repeat, {horizonMs: 30000.0, maxRows: 10.0}).rows,
    someObject({"eventId": "fight/rotation/iceflame-summoning-3252", "remainingMs": 20900.0}),
  )
})

[
  ("814E", "fight/opening/fire-iii-resolve-563"),
  ("814F", "fight/opening/blizzard-iii-resolve-760"),
]->Array.forEach(((id, eventId)) =>
  check("p9n", `recovers directly to the opening mage cast ${id}`, () => {
    let idle = createTimeline(document)
    equal(
      TimelineReplay.advance(
        idle,
        1000.0,
        Some("Ability"),
        Some(dict{"source": boss.name, "id": "8118"}),
      ).TimelineState.running,
      false,
    )
    let recovered = TimelineReplay.advance(
      idle,
      1000.0,
      Some("Ability"),
      Some(dict{"source": boss.name, "id": id}),
    )
    contains(
      TimelineRuntime.project(recovered, {horizonMs: 8000.0, maxRows: 10.0}).rows,
      someObject({"eventId": eventId, "remainingMs": 7900.0}),
    )
  })
)
