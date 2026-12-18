open EncounterTimelineScenario
let entry = registration("dt-raid-r6s")
let registration = entry
[
  ("en", "A668", "layer-1075", 16200.0, "Stack With Partner"),
  ("ko", "A668", "layer-1075", 16200.0, "파트너와 쉐어"),
  ("en", "A663", "double-style-4484", 20100.0, "Stack With Partner"),
  ("ko", "A663", "double-style-4484", 20100.0, "파트너와 쉐어"),
]->Array.forEach(((language, anchor, next, remainingMs, text)) =>
  checkAsync(
    "r6s-recovery",
    `recovers ${language} Sugarscape ${anchor} and subsequent Color Clash guidance`,
    async () => {
      let run = createDriver(registration, "r6s-recovery", Some(language), None)
      let boss: Input.actor = {
        id: "40000001",
        name: language == "en" ? "Sugar Riot" : "슈거 라이엇",
      }
      run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4EB"}))->ignore
      run.log(1000.0, Input.action(anchor, boss, None))->ignore
      equal(remaining(run, `/${next}`), Some(remainingMs))
      partial(
        run.log(2000.0, Input.cast("A68D", boss, None, None)).alerts,
        [
          {
            "messageKey": "storedPartners",
            "dueMs": 2000.0,
            "severity": "info",
            "durationMs": 3000.0,
          },
        ],
      )
      equal(run.tick(19999.0).alerts, [])
      partial(
        run.tick(20000.0).alerts,
        [
          {
            "messageKey": "global.stackWithPartner",
            "speechKey": "global.stackWithPartner",
            "dueMs": 20000.0,
            "severity": "alert",
            "durationMs": 3000.0,
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(
        translatedMessage(i18n, "global.stackWithPartner", Some({language: language})),
        Some(text),
      )
      run.log(21000.0, Input.cast("A68D", boss, None, None))->ignore
      run.log(22000.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
      equal(run.upcoming(), [])
      equal(run.tick(39000.0).alerts, [])
      equal(run.failures, [])
    },
  )
)
