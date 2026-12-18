open EncounterTimelineScenario
let registration = registration("dt-alliance-windurst-third-walk")
let boss: Input.actor = {id: "40000001", name: "Shantotto the Demon"}
[
  (Some("SystemLogMessage 29:80000001:7DC:0:1594:0"), 4.0, [8500.0]),
  (Some(Input.action("C40B", boss, None)), 6.0, [12500.0]),
  (None, 6.0, []),
]->Array.forEach(((setup, hits, warnings)) =>
  check("windurst-third-walk-fire", `uses observed Fire progress (${Driver.text(setup)})`, () => {
    let run = createDriver(registration, "windurst-fire", None, None)
    run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "558"}))->ignore
    setup->Option.forEach(line => run.log(100.0, line)->ignore)
    run.log(200.0, Input.cast("C418", boss, None, None))->ignore
    for roundIndex in Int.fromFloat(0.0) to Int.fromFloat(hits) - 1 {
      let index = Int.toFloat(roundIndex)
      let ability = index == 0.0 ? "C419" : "C41A"
      run.log(1000.0 +. index *. 2000.0, Input.cast(ability, boss, None, None))->ignore
      run.log(2000.0 +. index *. 2000.0, Input.action(ability, boss, None))->ignore
      equal(run.tick(2499.0 +. index *. 2000.0).alerts, [])
      run.tick(2500.0 +. index *. 2000.0)->ignore
    }
    equal(
      run.alerts
      ->Array.filter(alert => alert.messageKey == "global.getOut")
      ->Array.map(alert => alert.dueMs),
      warnings,
    )
    equal(run.failures, [])
  })
)

["en", "ko"]->Array.forEach(language =>
  checkAsync(
    "windurst-third-walk-fire",
    `keeps unknown Fire advice general in ${language} until Blizzard is observed`,
    async () => {
      let run = createDriver(registration, "windurst-fire-unknown", Some(language), None)
      let source: Input.actor = {...boss, name: language == "ko" ? "악마 샨토토" : boss.name}
      run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "558"}))->ignore
      run.log(100.0, Input.cast("C41A", source, None, None))->ignore
      run.log(200.0, Input.action("C41A", source, None))->ignore
      partial(
        run.session.alerts,
        [{"messageKey": "avoidFire", "dueMs": 200.0, "durationMs": 3000.0}],
      )
      let locale = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(
        translatedMessage(locale, "avoidFire", Some({language: language})),
        Some(language == "ko" ? "불 원형 장판 피하기" : "Avoid fire circles"),
      )
      run.log(1000.0, Input.action("C41B", source, None))->ignore
      run.log(2000.0, Input.cast("C418", source, None, None))->ignore
      partial(run.session.sharedState, {"fireSequenceLength": 6.0, "fireCount": 0.0})
      run.log(3000.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
      run.log(4000.0, Input.cast("C41A", source, None, None))->ignore
      run.log(5000.0, Input.action("C41A", source, None))->ignore
      partial(run.session.alerts, [{"messageKey": "avoidFire"}])
    },
  )
)
