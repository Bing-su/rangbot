open EncounterTimelineScenario
@send external fixed: (float, int) => string = "toFixed"
let entry = registration("dt-raid-r8s")
let registration = entry
let boss: Input.actor = {id: "40000001", name: "Howling Blade"}
let hit = (id, ~duration=11.8, ~name=boss.name, ()) =>
  `StartsCasting 14:${Driver.text(boss.id)}:${Driver.text(
      name,
    )}:${id}:Action:E0000000::${Driver.text(fixed(duration, 2))}:0:0:0:0`
let driver = (~language="en", ()) => {
  let run = createDriver(registration, "r8s-enrage", Some(language), None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4EF"}))->ignore
  run
}
check(
  "r8s-enrage",
  "keeps all four platform changes at cast end and stops after the fifth platform",
  () => {
    let run = driver()
    [
      (1000.0, "AA0A", 14.8, 15800.0, Some("numberedPlatform"), Some(1.0)),
      (20000.0, "A49C", 11.8, 31800.0, Some("numberedPlatform"), Some(2.0)),
      (40000.0, "A49C", 11.8, 51800.0, Some("numberedPlatform"), Some(3.0)),
      (60000.0, "A49C", 11.8, 71800.0, Some("finalPlatform"), None),
      (80000.0, "A49C", 11.8, 91800.0, None, None),
    ]->Array.forEach(((atMs, id, duration, dueMs, key, number)) => {
      run.log(atMs, hit(id, ~duration, ()))->ignore
      equal(run.tick(dueMs -. 1.0).alerts, [])
      let alerts = run.tick(dueMs).alerts
      partial(
        alerts,
        key == None
          ? []
          : [{"messageKey": key, "dueMs": dueMs, "severity": "info", "durationMs": 3000.0}],
      )
      equal(
        alertValues(alerts->Array.get(0))->Option.flatMap(values => values->Dict.get("number")),
        number->Option.map(value => ContentRuntime.Number(value)),
      )
    })
    equal(run.log(100000.0, Input.cast("A494", boss, None, None)).alerts, [])
  },
)

["en", "ko"]->Array.forEach(language =>
  checkAsync(
    "r8s-enrage",
    `keeps unnumbered platform advice on an unknown ${language} cut start`,
    async () => {
      let run = driver(~language, ())
      let name = language == "en" ? boss.name : "하울링 블레이드"
      run.log(0.0, "260 104:1:1:1:1")->ignore
      partial(
        run.log(100.0, Input.cast("A494", {...boss, name}, None, None)).alerts,
        [{"messageKey": "stackEight", "dueMs": 100.0, "durationMs": 15000.0}],
      )
      run.log(1000.0, hit("A49C", ~duration=11.8, ~name, ()))->ignore
      equal(run.tick(12799.0).alerts, [])
      partial(
        run.tick(12800.0).alerts,
        [
          {
            "messageKey": "unknownPlatform",
            "speechKey": "unknownPlatform",
            "dueMs": 12800.0,
            "severity": "info",
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(
        translatedMessage(i18n, "unknownPlatform", Some({language: language})),
        Some(
          language == "en"
            ? "Move if another platform remains"
            : "다른 플랫폼이 남았다면 이동",
        ),
      )
      run.log(14000.0, hit("A49C", ~duration=11.8, ~name, ()))->ignore
      run.log(15000.0, "Director 21:80034E6C:4000000F:4EF:00:00:00")->ignore
      equal(run.tick(25800.0).alerts, [])
    },
  )
)

[
  (Input.action("A82D", boss, None), 1.0),
  (Input.cast("AA02", boss, None, None), 1.0),
  (hit("AA0A", ~duration=14.8, ()), 2.0),
]->Array.forEach(((anchor, number)) =>
  check("r8s-enrage", `establishes platform progress from ${Driver.text(anchor)}`, () => {
    let run = driver()
    run.log(100.0, anchor)->ignore
    run.tick(16000.0)->ignore
    run.log(20000.0, hit("A49C", ()))->ignore
    partial(
      run.tick(31800.0).alerts,
      [{"messageKey": "numberedPlatform", "values": {"number": number}}],
    )
  })
)

check("r8s-enrage", "does not reuse a pre-wipe pull to number platform changes", () => {
  let run = driver()
  run.log(0.0, "260 104:1:0:1:1")->ignore
  run.log(10.0, "260 104:1:1:1:1")->ignore
  run.log(100.0, hit("A49C", ()))->ignore
  partial(run.tick(11900.0).alerts, [{"messageKey": "numberedPlatform", "values": {"number": 1.0}}])
  run.log(12000.0, "Director 21:80034E6C:4000000F:4EF:00:00:00")->ignore
  run.log(13000.0, hit("A49C", ()))->ignore
  partial(run.tick(24800.0).alerts, [{"messageKey": "unknownPlatform"}])
})

check("r8s-enrage", "does not rewind known progress on earlier opening signals", () => {
  let run = driver()
  run.log(100.0, hit("AA0A", ~duration=14.8, ()))->ignore
  run.tick(14900.0)->ignore
  run.log(20000.0, hit("A49C", ()))->ignore
  run.tick(31800.0)->ignore
  [
    Input.action("A82D", boss, None),
    Input.cast("AA02", boss, None, None),
    hit("AA0A", ~duration=14.8, ()),
  ]->Array.forEach(signal => {
    run.log(33000.0, signal)->ignore
  })
  partial(run.session.sharedState, {"platforms": 3.0})
  run.tick(47800.0)->ignore
  run.log(50000.0, hit("A49C", ()))->ignore
  partial(run.tick(61800.0).alerts, [{"messageKey": "numberedPlatform", "values": {"number": 3.0}}])
})
