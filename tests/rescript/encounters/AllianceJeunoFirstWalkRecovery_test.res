open EncounterTimelineScenario
let registration = registration("dt-alliance-jeuno-first-walk")
let scenarios = [
  {
    "name": "Prishe",
    "place": "141E",
    "source": "Prishe Of The Distant Chains",
    "localizedSource": "아득한 주박의 프리슈",
    "ability": "9FE8",
    "next": "knuckle-sandwich-100325",
    "remainingMs": 17500.0,
    "delayMs": 4000.0,
    "key": "prishe-knuckle-sandwich.smallCircle",
    "severity": "info",
    "durationMs": 7700.0,
    "en": "Outside small circle => in",
    "ko": "안쪽 원 바깥 => 안으로",
  },
  {
    "name": "Fafnir",
    "place": "141F",
    "source": "Fafnir The Forgotten",
    "localizedSource": "파프니르",
    "ability": "9F6E",
    "next": "offensive-posture-200242",
    "remainingMs": 9200.0,
    "delayMs": 0.0,
    "key": "common.getUnder",
    "severity": "info",
    "durationMs": 7000.0,
    "en": "Get Under",
    "ko": "대상 아래로",
  },
  {
    "name": "Ark Angels",
    "place": "1420",
    "source": "Ark Angel MR",
    "localizedSource": "아크 엔젤 MR",
    "ability": "A06C",
    "next": "meikyo-shisui-300222",
    "remainingMs": 7200.0,
    "delayMs": 5500.0,
    "key": "global.knockback",
    "severity": "alert",
    "durationMs": 3000.0,
    "en": "Knockback",
    "ko": "넉백",
  },
  {
    "name": "Shadow Lord",
    "place": "1418",
    "source": "Shadow Lord",
    "localizedSource": "어둠의 왕",
    "ability": "9F50",
    "next": "giga-slash-1-400221",
    "remainingMs": 7100.0,
    "delayMs": 0.0,
    "key": "shadow-lord-dark-nebula.lineSingleKnockback",
    "severity": "alert",
    "durationMs": 3000.0,
    "en": "Knockback from line",
    "ko": "선에서 넉백",
  },
]
["en", "ko"]->Array.forEach(language =>
  checkAsync(
    "jeuno-first-walk-recovery",
    `recovers Shadow Lord at Tera Slash with subsequent ${language} guidance`,
    async () => {
      let run = createDriver(registration, "jeuno-tera-recovery", Some(language), None)
      let boss: Input.actor = {
        id: "40000001",
        name: language == "ko" ? "어둠의 왕" : "Shadow Lord",
      }
      run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4E0"}))->ignore
      run.log(1000.0, Input.action("A0B9", boss, None))->ignore
      equal(remaining(run, "/giga-slash-nightfall-1-402487"), Some(27100.0))
      run.log(2000.0, Input.cast("9F50", boss, None, None))->ignore
      partial(
        run.session.alerts,
        [
          {
            "messageKey": "shadow-lord-dark-nebula.lineMultiKnockback",
            "speechKey": "shadow-lord-dark-nebula.lineMultiKnockback",
            "dueMs": 2000.0,
            "severity": "alert",
            "durationMs": 3000.0,
          },
        ],
      )
      let locale = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(
        translatedMessage(
          locale,
          "shadow-lord-dark-nebula.lineMultiKnockback",
          Some({language: language}),
        ),
        Some(language == "ko" ? "4연속 선에서 넉백" : "4x knockback from lines"),
      )
      run.log(3000.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
      equal(run.upcoming(), [])
      run.log(4000.0, Input.cast("9F50", boss, None, None))->ignore
      partial(run.session.alerts, [{"messageKey": "shadow-lord-dark-nebula.lineSingleKnockback"}])
      equal(run.failures, [])
    },
  )
)

[
  ("9FE7", "Prishe Of The Distant Chains"),
  ("9F96", "Fafnir The Forgotten"),
  ("A177", "Shadow Lord"),
]->Array.forEach(((ability, name)) =>
  check(
    "jeuno-first-walk-recovery",
    `does not mistake recurring ${ability} for a known timeline occurrence`,
    () => {
      let run = createDriver(registration, "jeuno-unknown-occurrence", None, None)
      run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4E0"}))->ignore
      run.log(1000.0, Input.cast(ability, {id: "40000001", name}, None, None))->ignore
      run.log(2000.0, Input.action(ability, {id: "40000001", name}, None))->ignore
      equal(run.upcoming(), [])
      equal(run.failures, [])
    },
  )
)

["en", "ko"]->Array.forEach(language => {
  scenarios->Array.forEach(scenario =>
    checkAsync(
      "jeuno-first-walk-recovery",
      `recovers ${scenario["name"]} (${language}) guidance from its seal`,
      async () => {
        let run = createDriver(registration, "jeuno-recovery", Some(language), None)
        run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4E0"}))->ignore
        run.log(
          20000.0,
          `SystemLogMessage 29:80000001:7DD:0:${Driver.text(scenario["place"])}:0`,
        )->ignore
        equal(remaining(run, `/${Driver.text(scenario["next"])}`), Some(scenario["remainingMs"]))
        run.log(
          21000.0,
          Input.cast(
            scenario["ability"],
            {
              id: "40000001",
              name: language == "ko" ? scenario["localizedSource"] : scenario["source"],
            },
            None,
            None,
          ),
        )->ignore
        equal(run.session.alerts->Array.length, scenario["delayMs"] == 0.0 ? 1 : 0)
        let immediate = run.session
        run.tick(21000.0 +. max(0.0, scenario["delayMs"] -. 1.0))->ignore
        equal(run.session.alerts, [])
        let delivered =
          scenario["delayMs"] == 0.0 ? immediate : run.tick(21000.0 +. scenario["delayMs"])
        partial(
          delivered.alerts,
          [
            {
              "messageKey": scenario["key"],
              "speechKey": scenario["key"],
              "severity": scenario["severity"],
              "dueMs": 21000.0 +. scenario["delayMs"],
              "durationMs": scenario["durationMs"],
            },
          ],
        )
        let locale = await ContentRuntime.createI18n(language, registration.catalogs)
        equal(
          translatedMessage(locale, scenario["key"], Some({language: language})),
          Some(language == "ko" ? scenario["ko"] : scenario["en"]),
        )
        run.log(30000.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
        equal(run.upcoming(), [])
        equal(run.failures, [])
      },
    )
  )
})

check(
  "jeuno-first-walk-recovery",
  "cancels Prishe's charged warning when observed combat ends before unseal",
  () => {
    let run = createDriver(registration, "jeuno-combat-exit", None, None)
    run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4E0"}))->ignore
    run.next(
      Driver.wire({
        "kind": "overlayEvent",
        "elapsedMs": 100.0,
        "payload": Driver.json({"type": "InCombat", "inACTCombat": true, "inGameCombat": true}),
      }),
    )->ignore
    run.log(20000.0, "SystemLogMessage 29:80000001:7DD:0:141E:0")->ignore
    run.log(
      21000.0,
      Input.cast("9FE8", {id: "40000001", name: "Prishe Of The Distant Chains"}, None, None),
    )->ignore
    run.next(
      Driver.wire({
        "kind": "overlayEvent",
        "elapsedMs": 22000.0,
        "payload": Driver.json({"type": "InCombat", "inACTCombat": false, "inGameCombat": false}),
      }),
    )->ignore
    run.tick(26000.0)->ignore
    equal(run.alerts, [])
    equal(run.upcoming(), [])
    run.log(30000.0, "SystemLogMessage 29:80000001:7DD:0:141F:0")->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("fafnir/arena"),
    )
    equal(remaining(run, "/offensive-posture-200242"), Some(9200.0))
    equal(run.failures, [])
  },
)

check(
  "jeuno-first-walk-recovery",
  "keeps a recovered arena running on the first out-of-combat snapshot",
  () => {
    let run = createDriver(registration, "jeuno-initial-combat", None, None)
    run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4E0"}))->ignore
    run.log(20000.0, "SystemLogMessage 29:80000001:7DD:0:141E:0")->ignore
    run.next(
      Driver.wire({
        "kind": "overlayEvent",
        "elapsedMs": 20100.0,
        "payload": Driver.json({"type": "InCombat", "inACTCombat": false, "inGameCombat": false}),
      }),
    )->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("prishe/arena"),
    )
    equal(remaining(run, "/knuckle-sandwich-100325"), Some(17400.0))
    equal(run.failures, [])
  },
)
