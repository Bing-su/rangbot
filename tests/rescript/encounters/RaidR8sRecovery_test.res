open EncounterTimelineScenario
let entry = registration("dt-raid-r8s")
let registration = entry
let driver = language => {
  let run = createDriver(registration, "r8s-recovery", Some(language), None)
  let boss: Input.actor = {
    id: "40000001",
    name: language == "en" ? "Howling Blade" : "하울링 블레이드",
  }
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4EF"}))->ignore
  (run, boss)
}
[("en", "big AoE!"), ("ko", "강한 전체 공격!")]->Array.forEach(((language, text)) =>
  checkAsync(
    "r8s-recovery",
    `recovers Ravenous Saber and its subsequent ${language} warning`,
    async () => {
      let (run, boss) = driver(language)
      run.log(1000.0, "257 101:800375A9:00080004:01:F3:0000")->ignore
      equal(remaining(run, "/ravenous-saber-1-3568"), Some(13000.0))
      partial(
        run.log(2000.0, Input.cast("A749", boss, None, None)).alerts,
        [
          {
            "messageKey": "global.bigAoe",
            "speechKey": "global.bigAoe",
            "severity": "info",
            "dueMs": 2000.0,
            "durationMs": 7000.0,
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translatedMessage(i18n, "global.bigAoe", Some({language: language})), Some(text))
      run.log(3000.0, "Director 21:80034E6C:4000000F:4EF:00:00:00")->ignore
      equal(run.upcoming(), [])
      equal(run.failures, [])
    },
  )
)

[("en", "Light Party Platform"), ("ko", "4:4 그룹별 플랫폼")]->Array.forEach(((
  language,
  text,
)) =>
  checkAsync(
    "r8s-recovery",
    `recovers phase two and its timed ${language} platform warning`,
    async () => {
      let (run, boss) = driver(language)
      run.log(1000.0, Input.action("A82D", boss, None))->ignore
      equal(remaining(run, "/quake-iii-6623"), Some(56300.0))
      equal(run.tick(50299.0).alerts, [])
      partial(
        run.tick(50300.0).alerts,
        [{"messageKey": "platform", "speechKey": "platform", "dueMs": 50300.0, "severity": "info"}],
      )
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translatedMessage(i18n, "platform", Some({language: language})), Some(text))
      partial(
        run.log(60000.0, Input.cast("A45A", boss, None, None)).alerts,
        [{"messageKey": "global.healerGroups", "dueMs": 60000.0, "severity": "alert"}],
      )
      run.log(61000.0, "Director 21:80034E6C:4000000F:4EF:00:00:00")->ignore
      equal(run.upcoming(), [])
      equal(run.tick(100000.0).alerts, [])
      equal(run.failures, [])
    },
  )
)
