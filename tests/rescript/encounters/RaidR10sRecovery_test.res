open RedHotSavageFixture
["en", "ko"]->Array.forEach(language => {
  [
    {
      "id": "B5D9",
      "next": "transition-xtreme-spectacular-line",
      "remainingMs": 7800.0,
      "messageKey": "global.spread",
      "severity": "info",
      "en": "Spread",
      "ko": "산개",
    },
    {
      "id": "B381",
      "next": "snaking-alley-oop-inferno-1",
      "remainingMs": 12000.0,
      "messageKey": "global.spread",
      "severity": "info",
      "en": "Spread",
      "ko": "산개",
    },
    {
      "id": "B5AE",
      "next": "insane-air-2-insane-air-1",
      "remainingMs": 14900.0,
      "messageKey": "finalSpreadStack",
      "severity": "alert",
      "en": "Out + Spread => Stack Near Blue",
      "ko": "밖으로 + 산개 => 블루 가까이 모이기",
    },
  ]->Array.forEach(scenario =>
    checkAsync(
      "r10s-recovery",
      `restores the forecast and subsequent personal guidance at ${scenario["id"]} in ${language}`,
      async () => {
        let run = driver(~job=24.0, ~logLanguage=language, ())
        let source: Input.actor = {...red, name: language == "ko" ? "레드 핫" : "Red Hot"}
        run.log(1000.0, action(scenario["id"], ~source, ()))->ignore
        equal(remaining(run, `/${Driver.text(scenario["next"])}`), Some(scenario["remainingMs"]))
        partial(
          run.log(2000.0, marker("0294", ())).alerts,
          [
            {
              "messageKey": scenario["messageKey"],
              "speechKey": scenario["messageKey"],
              "severity": scenario["severity"],
              "dueMs": 2000.0,
              "durationMs": 3000.0,
            },
          ],
        )
        let locale = await ContentRuntime.createI18n(language, registration.catalogs)
        equal(
          translatedMessage(locale, scenario["messageKey"], Some({language: language})),
          Some(language == "ko" ? scenario["ko"] : scenario["en"]),
        )
        run.log(3000.0, wipe)->ignore
        equal(run.upcoming(), [])
        partial(
          run.log(4000.0, marker("0294", ())).alerts,
          [{"messageKey": "global.spread", "severity": "info"}],
        )
        equal(run.failures, [])
      },
    )
  )
})
