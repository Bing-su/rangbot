module F = LightHeavyweightFixture
open F

let action = (run: Driver.driver, atMs, id, source) => run.log(atMs, Input.action(id, source, None))
let casting = (run: Driver.driver, atMs, id, source) =>
  run.log(atMs, Input.cast(id, source, None, None))
let wipe = (run: Driver.driver, atMs, territory) =>
  run.log(atMs, "Director 21:80034E6C:4000000F:" ++ territory ++ ":00:00:00")->ignore
let knownPlayer = (run: Driver.driver, player: Input.actor) =>
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0,
      "playerId": player.id,
      "playerName": player.name,
      "job": 19,
    }),
  )->ignore
let englishAndKorean = ["en", "ko"]
let localized = async (raid, language, key, text) => {
  let i18n = await ContentRuntime.createI18n(language, entry(raid).catalogs)
  equal(translated(i18n, language, key), Some(text))
}

module Honey = {
  let raid = "r2s"
  let queen = boss("Honey B. Lovely")
  let player = actor("10000001", "Player")
  let other = actor("10000002", "Other")
  let spreadOther = "TargetIcon 1B:10000002:Other:0000:0000:0203:0000:0000:0000"
  let heart = effect => Input.gain(effect, queen, player, None, None)
  let logHeart = (run: Driver.driver, atMs, effect) => run.log(atMs, heart(effect))
  let start = () => {
    let run = driver(raid, "r2s-recovery", None, None)
    snapshot(run, "4CC")
    knownPlayer(run, player)
    run
  }
  [
    ("en", "Honey B. Lovely", "Spreads & Towers"),
    ("ko", "허니 B. 러블리", "산개 / 기둥"),
  ]->Array.forEach(((language, name, text)) =>
    checkAsync(
      raid,
      "recovers both forecasts and subsequent personal guidance in " ++ language,
      async () => {
        let run = start()
        equal(run.upcoming(), [])
        equal(action(run, 1000.0, "9C25", boss(name)).alerts, [])
        equal(visible(run, "/honey-b-live-2nd-beat-2539"), Some(6300.0))
        partial(
          logHeart(run, 1100.0, "F53").alerts,
          [
            {
              "messageKey": "heart.oneStart",
              "speechKey": "heart.oneStart",
              "dueMs": 1100,
              "durationMs": 3000,
            },
          ],
        )
        await localized(raid, language, "heart.oneStart", text)
        run.log(1200.0, spreadOther)->ignore
        partial(run.tick(1300.0).alerts, [{"messageKey": "global.getTowers", "dueMs": 1300}])
        equal(run.failures, [])
      },
    )
  )
  check(
    raid,
    "does not invent a personal assignment when only the second beat was recovered",
    () => {
      let run = start()
      action(run, 1000.0, "9C25", queen)->ignore
      run.log(1100.0, spreadOther)->ignore
      equal(run.tick(1200.0).alerts, [])
    },
  )
  [
    ("en", "Honey B. Lovely", "Defamations"),
    ("ko", "허니 B. 러블리", "광역 대상자"),
  ]->Array.forEach(((language, name, text)) =>
    checkAsync(
      raid,
      "keeps third-beat recovery advice generic and timely in " ++ language,
      async () => {
        let run = start()
        action(run, 1000.0, "9C26", boss(name))->ignore
        equal(visible(run, "/honey-b-live-3rd-beat-4128"), Some(6300.0))
        run.log(1100.0, Input.gain("F5E", queen, other, Some("00"), Some(26.0)))->ignore
        equal(run.tick(21099.0).alerts, [])
        partial(
          run.tick(21100.0).alerts,
          [
            {
              "messageKey": "defamations",
              "speechKey": "defamations",
              "severity": "alert",
              "dueMs": 21100,
              "durationMs": 6000,
            },
          ],
        )
        await localized(raid, language, "defamations", text)
        wipe(run, 22000.0, "4CC")
        equal(run.upcoming(), [])
        equal(run.tick(47100.0).alerts, [])
        equal(run.failures, [])
      },
    )
  )
  check(raid, "preserves an observed assignment on a duplicate beat resolution", () => {
    let run = start()
    action(run, 1000.0, "9C25", queen)->ignore
    logHeart(run, 1100.0, "F53")->ignore
    action(run, 1200.0, "9C25", queen)->ignore
    run.log(1300.0, spreadOther)->ignore
    partial(run.tick(1400.0).alerts, [{"messageKey": "global.getTowers"}])
  })
  check(raid, "does not regress the recovered beat on an older phase observation", () => {
    let run = start()
    action(run, 1000.0, "9C25", queen)->ignore
    action(run, 1100.0, "9C24", queen)->ignore
    partial(logHeart(run, 1200.0, "F53").alerts, [{"messageKey": "heart.oneStart", "dueMs": 1200}])
  })
  [("cast", casting), ("execution", action)]->Array.forEach(((name, transition)) =>
    check(raid, "clears the second beat's role and pending markers on " ++ name, () => {
      let run = start()
      action(run, 1000.0, "9C25", queen)->ignore
      logHeart(run, 1100.0, "F53")->ignore
      run.log(1200.0, "TargetIcon 1B:10000001:Player:0000:0000:0203:0000:0000:0000")->ignore
      transition(run, 1250.0, "9C26", queen)->ignore
      equal(run.tick(1300.0).alerts, [])
      run.log(2300.0, spreadOther)->ignore
      equal(run.tick(2400.0).alerts, [])
    })
  )
  check(raid, "cancels a first-beat reminder when a later beat is established", () => {
    let run = start()
    casting(run, 0.0, "9C24", queen)->ignore
    logHeart(run, 100.0, "F53")->ignore
    action(run, 1000.0, "9C25", queen)->ignore
    equal(run.tick(17100.0).alerts, [])
  })
  check(
    raid,
    "keeps the first-beat reminder across its own cast resolution and resets on wipe",
    () => {
      let run = start()
      casting(run, 0.0, "9C24", queen)->ignore
      logHeart(run, 100.0, "F53")->ignore
      action(run, 1500.0, "9C24", queen)->ignore
      partial(run.tick(17100.0).alerts, [{"messageKey": "heart.one", "dueMs": 17100}])
      action(run, 18000.0, "9C26", queen)->ignore
      wipe(run, 19000.0, "4CC")
      casting(run, 20000.0, "9C24", queen)->ignore
      logHeart(run, 20100.0, "F53")->ignore
      partial(run.tick(37100.0).alerts, [{"messageKey": "heart.one", "dueMs": 37100}])
    },
  )
}

module Brute = {
  let raid = "r3s"
  let start = (language, id) => {
    let run = driver(raid, "r3s-recovery", Some(language), None)
    let source = boss(language == "en" ? "Brute Bomber" : "브루트 봄버")
    snapshot(run, "4CE")
    action(run, 1000.0, id, source)->ignore
    (run, source)
  }
  englishAndKorean->Array.forEach(language => {
    checkAsync(
      raid,
      "recovers first Doping and subsequent lariat guidance in " ++ language,
      async () => {
        let (run, source) = start(language, "9407")
        equal(visible(run, "/middle-1340"), Some(24700.0))
        partial(
          casting(run, 2000.0, "93D9", source).alerts,
          [
            {
              "messageKey": "inSpread",
              "speechKey": "inSpread",
              "severity": "info",
              "dueMs": 2000,
              "durationMs": 3000,
            },
          ],
        )
        await localized(
          raid,
          language,
          "inSpread",
          language == "en" ? "In + Spread" : "안으로 + 산개",
        )
        wipe(run, 3000.0, "4CE")
        equal(run.upcoming(), [])
        equal(run.failures, [])
      },
    )
    checkAsync(
      raid,
      "recovers second Doping and preserves the special reminder in " ++ language,
      async () => {
        let (run, source) = start(language, "9427")
        equal(
          visible(run, "/octoboom-bombarian-special-quadroboom-bombarian-special-3899"),
          Some(19100.0),
        )
        casting(run, 2000.0, "940A", source)->ignore
        equal(run.tick(21999.0).alerts, [])
        partial(
          run.tick(22000.0).alerts,
          [
            {
              "messageKey": "global.stackWithPartner",
              "speechKey": "global.stackWithPartner",
              "severity": "alert",
              "dueMs": 22000,
              "durationMs": 7000,
            },
          ],
        )
        await localized(
          raid,
          language,
          "global.stackWithPartner",
          language == "en" ? "Stack With Partner" : "파트너와 쉐어",
        )
        casting(run, 23000.0, "940A", source)->ignore
        wipe(run, 24000.0, "4CE")
        equal(run.upcoming(), [])
        equal(run.tick(43000.0).alerts, [])
        equal(run.failures, [])
      },
    )
  })
}

module Wicked = {
  let raid = "r4s"
  let start = language => {
    let run = driver(raid, "r4s-recovery", Some(language), None)
    let source = boss(language == "en" ? "Wicked Thunder" : "위키드 선더")
    snapshot(run, "4D0")
    knownPlayer(run, actor("10000001", "Player"))
    (run, source)
  }
  englishAndKorean->Array.forEach(language => {
    checkAsync(
      raid,
      "recovers Transplant forecasts and subsequent Field guidance in " ++ language,
      async () => {
        let (run, source) = start(language)
        partial(
          action(run, 1000.0, "98D3", source).alerts,
          [
            {
              "messageKey": "fieldDodge",
              "speechKey": "fieldDodge",
              "dueMs": 1000,
              "durationMs": 3000,
              "severity": "info",
            },
          ],
        )
        equal(visible(run, "/fulminous-field-1-3239"), Some(10200.0))
        await localized(
          raid,
          language,
          "fieldDodge",
          language == "en" ? "Dodge w/Partner x7" : "파트너와 함께 피하기 x7",
        )
        action(run, 2000.0, "90FE", source)->ignore
        action(run, 5000.0, "98CD", source)->ignore
        partial(
          action(run, 8000.0, "98CD", source).alerts,
          [{"messageKey": "global.spread", "dueMs": 8000, "durationMs": 3000, "severity": "info"}],
        )
        wipe(run, 9000.0, "4D0")
        equal(run.upcoming(), [])
        equal(run.failures, [])
      },
    )
    checkAsync(
      raid,
      "recovers Cross Tail forecasts and the timely tank instruction in " ++ language,
      async () => {
        let (run, source) = start(language)
        casting(run, 1000.0, "95F2", source)->ignore
        equal(visible(run, "/cross-tail-switch-x10-4081"), Some(5000.0))
        equal(run.tick(3999.0).alerts, [])
        partial(
          run.tick(4000.0).alerts,
          [
            {
              "messageKey": "tankLimitBreak",
              "speechKey": "tankLimitBreak",
              "dueMs": 4000,
              "durationMs": 3000,
              "severity": "alarm",
            },
          ],
        )
        await localized(
          raid,
          language,
          "tankLimitBreak",
          language == "en" ? "LB3!" : "탱 3단 리밋!",
        )
        casting(run, 5000.0, "95F2", source)->ignore
        wipe(run, 6000.0, "4D0")
        equal(run.upcoming(), [])
        equal(run.tick(8000.0).alerts, [])
        equal(run.failures, [])
      },
    )
  })
}
