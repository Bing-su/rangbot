open TyrantSavageFixture
["en", "ko"]->Array.forEach(language => {
  [
    {
      "name": "Charybdistopia",
      "anchor": cast("B425", ()),
      "next": "charybdistopia",
      "remainingMs": 5000.0,
      "follow": cast("B429", ()),
      "messageKey": "global.bigAoe",
      "severity": "info",
      "durationMs": 6000.0,
      "en": "big AoE!",
      "ko": "강한 전체 공격!",
    },
    {
      "name": "Meteorain",
      "anchor": action("B434"),
      "next": "meteor-markers-1",
      "remainingMs": 1100.0,
      "follow": marker("00F4", ()),
      "messageKey": "meteorOnYou",
      "severity": "alarm",
      "durationMs": 3000.0,
      "en": "Meteor on YOU",
      "ko": "메테오 대상자",
    },
    {
      "name": "Avalanche",
      "anchor": action("B448"),
      "next": "massive-meteor-x5",
      "remainingMs": 1100.0,
      "follow": cast("B44E", ()),
      "messageKey": "towerWest",
      "severity": "info",
      "durationMs": 3000.0,
      "en": "Tower Knockback to West",
      "ko": "탑 넉백 서쪽으로",
    },
    {
      "name": "Ecliptic",
      "anchor": action("B452"),
      "next": "mammoth-meteor-x2",
      "remainingMs": 7100.0,
      "follow": cast("B45A", ()),
      "messageKey": "fourWayBehind",
      "severity": "alert",
      "durationMs": 3000.0,
      "en": "Intercardinal Line Stack, Get behind",
      "ko": "대각선 쉐어, 뒤로 가기",
    },
  ]->Array.forEach(scenario =>
    checkAsync(
      "r11s-recovery",
      `restores ${scenario["name"]} in ${language} and its subsequent guidance`,
      async () => {
        let run = createDriver(registration, "r11s-recovery", Some(language), None)
        let bossName = language == "ko" ? "더 타이런트" : "The Tyrant"
        run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "52D"}))->ignore
        run.next(
          Driver.wire({
            "kind": "playerSnapshot",
            "elapsedMs": 0.0,
            "playerId": "10FF0001",
            "playerName": "Player",
            "job": 24.0,
          }),
        )->ignore
        run.log(1000.0, scenario["anchor"]->String.replaceAll("The Tyrant", bossName))->ignore
        equal(remaining(run, `/${Driver.text(scenario["next"])}`), Some(scenario["remainingMs"]))
        if scenario["name"] == "Ecliptic" {
          run.log(1100.0, tether())->ignore
        }
        partial(
          run.log(2000.0, scenario["follow"]->String.replaceAll("The Tyrant", bossName)).alerts,
          [
            {
              "messageKey": scenario["messageKey"],
              "speechKey": scenario["messageKey"],
              "severity": scenario["severity"],
              "durationMs": scenario["durationMs"],
              "dueMs": 2000.0,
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
          run.log(4000.0, cast("B45A", ~seconds=1.5, ~source=bossName, ())).alerts,
          [{"messageKey": "fourWay", "dueMs": 4000.0}],
        )
        equal(run.failures, [])
      },
    )
  )
})
