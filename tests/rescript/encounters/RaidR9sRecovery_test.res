open VampFataleSavageFixture
[
  ("en", "Vamp Fatale", "big AoE!"),
  ("ko", "뱀프 파탈", "강한 전체 공격!"),
]->Array.forEach(((language, name, text)) =>
  checkAsync(
    "r9s-recovery",
    `recovers a cut start at Undead Deathmatch with ${language} follow-up`,
    async () => {
      let run = driver(~job=24.0, ~logLanguage=language, ())
      let boss: Input.actor = {id: "40000001", name}
      run.log(1000.0, Input.action("B3A0", boss, None))->ignore
      equal(remaining(run, "/bloody-bondage"), Some(1200.0))
      partial(
        run.log(115000.0, cast("B344", ~source=boss, ())).alerts,
        [
          {
            "messageKey": "global.bigAoe",
            "speechKey": "global.bigAoe",
            "severity": "info",
            "durationMs": 3000.0,
            "dueMs": 115000.0,
          },
        ],
      )
      let locale = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translatedMessage(locale, "global.bigAoe", Some({language: language})), Some(text))
      run.log(116000.0, wipe)->ignore
      equal(run.upcoming(), [])
      equal(run.failures, [])
    },
  )
)

[("en", "Vamp Fatale", "Get Towers"), ("ko", "뱀프 파탈", "탑 들어가기")]->Array.forEach(((
  language,
  name,
  text,
)) =>
  checkAsync(
    "r9s-recovery",
    `recovers a missing branch at the Pulping cast with ${language} follow-up`,
    async () => {
      let run = driver(~job=24.0, ~logLanguage=language, ())
      let boss: Input.actor = {id: "40000001", name}
      run.log(0.0, "260 104:1:0:1:1")->ignore
      run.log(10.0, "260 104:1:1:1:1")->ignore
      run.tick(429410.0)->ignore
      run.log(439410.0, cast("B373", ~source=boss, ()))->ignore
      equal(remaining(run, "/pulping-pulse-1"), Some(4000.0))
      run.log(439810.0, cast("B373", ~source=boss, ()))->ignore
      equal(remaining(run, "/pulping-pulse-1"), Some(3600.0))
      partial(
        run.log(444410.0, cast("B3A0", ~source=boss, ())).alerts,
        [
          {
            "messageKey": "global.getTowers",
            "speechKey": "global.getTowers",
            "severity": "alert",
            "durationMs": 3000.0,
            "dueMs": 444410.0,
          },
        ],
      )
      let locale = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translatedMessage(locale, "global.getTowers", Some({language: language})), Some(text))
      run.log(445000.0, wipe)->ignore
      equal(run.upcoming(), [])
      equal(run.failures, [])
    },
  )
)

check("r9s-recovery", "does not treat a recurring Pulping cast as a cold-start anchor", () => {
  let run = driver()
  run.log(1000.0, cast("B373", ()))->ignore
  equal(run.upcoming(), [])
  equal(run.tick(5000.0).alerts, [])
})
