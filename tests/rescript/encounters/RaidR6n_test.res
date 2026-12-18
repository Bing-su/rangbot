open EncounterTimelineScenario
let entry = registration("dt-raid-r6n")
let registration = entry
let playerId = "10FF0001"
let driver = () => {
  let run = createDriver(registration, "r6n", Some("ko"), None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4EA"}))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": playerId,
      "playerName": "Player",
      "job": 24.0,
    }),
  )->ignore
  run
}
let cast = id => Input.cast(id, {id: "40000001", name: "슈거 라이엇"}, None, None)
let marker = (id, target) => `TargetIcon 1B:${target}:Player:0000:0000:${id}:0000:0000:0000`
check("r6n", "discards an incomplete Color Riot pair on wipe", () => {
  let run = driver()
  equal(run.log(100.0, marker("0156", playerId)).alerts, [])
  run.log(200.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
  equal(run.log(300.0, marker("0156", "10FF0002")).alerts, [])
  partial(
    run.log(400.0, marker("0156", "10FF0003")).alerts,
    [{"messageKey": "global.avoidTankCleave", "severity": "info", "dueMs": 400.0}],
  )
})

[
  ("A66F", "global.aoe"),
  ("A675", "global.spread"),
  ("A65B", "waterStacks"),
  ("A65C", "waterStacks"),
  ("A65E", "landSpread"),
]->Array.forEach(((id, messageKey)) =>
  check("r6n", `warns on ${id} at receipt with the Korean source name`, () => {
    partial(driver().log(100.0, cast(id)).alerts, [{"messageKey": messageKey, "dueMs": 100.0}])
  })
)

check(
  "r6n",
  "keeps Fire and Thunder suppression separate and ignores the upstream unmatched Thunder ID",
  () => {
    let run = driver()
    partial(run.log(100.0, cast("A65B")).alerts, [{"messageKey": "waterStacks"}])
    equal(run.log(200.0, cast("A65C")).alerts, [])
    equal(run.log(300.0, cast("A65D")).alerts, [])
    partial(run.log(400.0, cast("A65E")).alerts, [{"messageKey": "landSpread"}])
    partial(run.log(5100.0, cast("A65C")).alerts, [{"messageKey": "waterStacks"}])
  },
)

check(
  "r6n",
  "uses the Pudding Party target and consumes Color Riot markers in pairs by actor ID",
  () => {
    let run = driver()
    partial(run.log(100.0, marker("0131", playerId)).alerts, [{"messageKey": "global.stackOnYou"}])
    equal(run.log(200.0, marker("0156", "10FF0002")).alerts, [])
    partial(
      run.log(300.0, marker("0156", playerId)).alerts,
      [{"messageKey": "global.tankCleaveOnYou", "severity": "info"}],
    )
    equal(run.log(400.0, marker("0156", "10FF0002")).alerts, [])
    partial(
      run.log(500.0, marker("0156", "10FF0003")).alerts,
      [{"messageKey": "global.avoidTankCleave", "severity": "info"}],
    )
  },
)

[
  ("A65B", "Healer Groups (in water)", "물에서 힐러 그룹 쉐어"),
  ("A65E", "Spread (not in water)", "땅에서 산개"),
]->Array.forEach(((id, en, ko)) =>
  checkAsync("r6n", `renders display and speech for ${id} in both languages`, async () => {
    let alert = EncounterScenario.at(driver().log(100.0, cast(id)).alerts, 0)
    if alert.speechKey == None {
      JsError.throwWithMessage("Missing river instruction")
    }
    let locale = await ContentRuntime.createI18n("en", registration.catalogs)
    [("en", en), ("ko", ko)]->Array.forEach(
      ((language, expected)) => {
        equal(
          translatedMessage(locale, alert.messageKey, Some({language: language})),
          Some(expected),
        )
        equal(
          translatedMessage(locale, alert.speechKey->Option.getOrThrow, Some({language: language})),
          Some(expected),
        )
      },
    )
  })
)
