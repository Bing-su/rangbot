open EncounterTimelineScenario
let boss: Input.actor = {id: "40000001", name: "Hippokampos"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let third: Input.actor = {id: "10000003", name: "Third"}
let zoneId = "3ED"
let registered = () => {
  let registration = registration("ew-raid-p2s")

  registration
}
let enter = () => {
  let driver = createDriver(registered(), "p2s", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": zoneId, "elapsedMs": 0.0}))->ignore
  driver.log(
    1.0,
    `ChangePrimaryPlayer 02:${Driver.text(player.id)}:${Driver.text(player.name)}`,
  )->ignore
  driver
}
let warnings = async (frame: SessionFrame.t) => {
  let i18n = await ContentRuntime.createI18n("en", registered().catalogs)
  frame.alerts->Array.map((alert: SessionFrame.alert) => {
    let messageKey = alert.messageKey
    let values = renderValues(alert)
    let severity = severity(alert)
    let dueMs = alert.dueMs
    let durationMs = duration(alert)
    let speechKey = alert.speechKey

    let en = translatedMessage(i18n, messageKey, Some({language: "en", ?values}))
    let ko = translatedMessage(i18n, messageKey, Some({language: "ko", ?values}))
    {
      "en": en,
      "ko": ko,
      "severity": severity,
      "dueMs": dueMs,
      "durationMs": durationMs,
      "spoken": speechKey != None,
    }
  })
}
let tether = (target: Input.actor) => {
  `Tether 23:${Driver.text(boss.id)}:${Driver.text(boss.name)}:${Driver.text(
      target.id,
    )}:${Driver.text(target.name)}:0000:0000:0054:0:0:0`
}
let marker = (id, target: Input.actor) => {
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:0000:0000:0000`
}
checkAsync(
  "p2s",
  "shows both Avarice marks when the second arrives and voices only the personal assignment",
  async () => {
    let run = enter()
    run.log(134500.0, Input.gain("AD0", boss, player, Some("00"), Some(23.0)))->ignore
    equal(run.tick(134699.0).alerts, [])
    equal(
      await warnings(run.log(134700.0, Input.gain("AD0", boss, other, Some("00"), Some(23.0)))),
      [
        {
          "en": "Avarice on YOU",
          "ko": "내가 징 대상자",
          "severity": "alert",
          "dueMs": 134700.0,
          "durationMs": 3000.0,
          "spoken": true,
        },
        {
          "en": "Marks: Player, Other",
          "ko": "징: Player, Other",
          "severity": "info",
          "dueMs": 134700.0,
          "durationMs": 3000.0,
          "spoken": false,
        },
      ],
    )
    equal(run.tick(135000.0).alerts, [])
    equal(run.tick(151499.0).alerts, [])
    partial(
      await warnings(run.tick(151500.0)),
      [{"en": "Away from Group", "severity": "alarm", "dueMs": 151500.0}],
    )
    run.log(364400.0, Input.gain("AD0", boss, third, Some("00"), Some(23.0)))->ignore
    equal(run.tick(364899.0).alerts, [])
    equal(
      await warnings(run.tick(364900.0)),
      [
        {
          "en": "Marks: Third, ???",
          "ko": "징: Third, ???",
          "severity": "info",
          "dueMs": 364900.0,
          "durationMs": 3000.0,
          "spoken": true,
        },
      ],
    )
  },
)

check(
  "p2s",
  "cancels an unresolved Avarice pair and its personal movement timer when the pull ends",
  () => {
    let run = enter()
    run.log(100.0, Input.gain("AD0", boss, player, Some("00"), Some(23.0)))->ignore
    run.log(200.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
    equal(run.tick(17100.0).alerts, [])
    equal(run.alerts, [])
  },
)

[true, false]->Array.forEach(effectObserved =>
  checkAsync(
    "p2s",
    `uses a late personal flare for the current Coherence only (first effect observed ${Driver.text(
        effectObserved,
      )})`,
    async () => {
      let run = enter()
      run.log(69900.0, Input.cast("681B", boss, None, Some({castTimeSeconds: 12.0})))->ignore
      equal(
        await warnings(run.log(70000.0, tether(player))),
        [
          {
            "en": "Flare Tether",
            "ko": "플레어 선",
            "severity": "info",
            "dueMs": 70000.0,
            "durationMs": 3000.0,
            "spoken": true,
          },
        ],
      )
      equal(run.tick(75900.0).alerts, [])
      if effectObserved {
        run.log(81900.0, Input.action("681B", boss, None))->ignore
      }
      run.log(425800.0, Input.cast("681B", boss, None, Some({castTimeSeconds: 12.0})))->ignore
      if effectObserved {
        run.log(425900.0, tether(other))->ignore
      }
      equal(run.tick(431799.0).alerts, [])
      equal(
        await warnings(run.tick(431800.0)),
        [
          {
            "en": "Line Stack (behind tank)",
            "ko": "직선 쉐어 (탱커 뒤로)",
            "severity": "alert",
            "dueMs": 431800.0,
            "durationMs": 3000.0,
            "spoken": true,
          },
        ],
      )
    },
  )
)

["681A", "681C"]->Array.forEach(impact =>
  checkAsync(
    "p2s",
    `clears Coherence from the surviving ${impact} impact when the cast and initial hit are lost`,
    async () => {
      let run = enter()
      run.log(70000.0, tether(player))->ignore
      let impactAtMs = impact == "681A" ? 82600.0 : 85100.0
      run.log(impactAtMs, Input.action(impact, boss, None))->ignore
      run.log(425800.0, Input.cast("681B", boss, None, Some({castTimeSeconds: 12.0})))->ignore
      partial(
        await warnings(run.tick(431800.0)),
        [{"en": "Line Stack (behind tank)", "dueMs": 431800.0}],
      )
    },
  )
)

[
  {
    "offset": 0.0,
    "opening": "0103",
    "squareAcross": "0091",
    "squareBoss": "0092",
    "triangle": "0095",
  },
  {
    "offset": 32.0,
    "opening": "0123",
    "squareAcross": "00B1",
    "squareBoss": "00B2",
    "triangle": "00B5",
  },
]->Array.forEach(sample =>
  checkAsync(
    "p2s",
    `decodes Kampeos Harma with overhead marker offset ${Driver.text(sample["offset"])}`,
    async () => {
      let run = enter()
      equal(run.log(26300.0, marker(sample["opening"], other)).alerts, [])
      equal(run.log(248000.0, marker(sample["squareAcross"], other)).alerts, [])
      let across = run.log(248001.0, marker(sample["squareAcross"], player))
      partial(
        await warnings(across),
        [
          {
            "en": "#1 Square, go across",
            "ko": "#1 네모, 보스 대각 발판으로",
            "severity": "alarm",
          },
        ],
      )
      partial(across.alerts, [{"speechKey": "squareAcrossSpeech", "values": {"num": 1.0}}])
      partial(
        await warnings(run.log(248002.0, marker(sample["squareBoss"], player))),
        [
          {
            "en": "#2 Square, boss tile",
            "ko": "#2 네모, 보스 발판으로",
            "severity": "alert",
          },
        ],
      )
      partial(
        await warnings(run.log(248003.0, marker(sample["triangle"], player))),
        [{"en": "#1 Triangle", "ko": "#1 세모", "severity": "info"}],
      )
    },
  )
)

checkAsync(
  "p2s",
  "keeps the source duration split for Channeling Flow and the cast-relative Shockwave warning",
  async () => {
    let run = enter()
    run.log(108200.0, Input.cast("682F", boss, None, Some({castTimeSeconds: 7.7})))->ignore
    equal(run.tick(110899.0).alerts, [])
    partial(await warnings(run.tick(110900.0)), [{"en": "Knockback", "dueMs": 110900.0}])
    equal(run.log(171900.0, Input.gain("AD2", boss, other, Some("00"), Some(13.0))).alerts, [])
    partial(
      await warnings(run.log(172000.0, Input.gain("AD2", boss, player, Some("00"), Some(13.0)))),
      [{"en": "Arrow First", "ko": "화살표 처리 먼저"}],
    )
    partial(
      await warnings(run.log(304400.0, Input.gain("AD5", boss, player, Some("00"), Some(28.0)))),
      [{"en": "Spread First", "ko": "산개 먼저"}],
    )
  },
)

check("p2s", "an early Coherence impact cancels only its pending stack decision", () => {
  let run = enter()
  let cast = Input.cast("681B", boss, None, Some({castTimeSeconds: 12.0}))
  run.log(100.0, cast)->ignore
  run.log(150.0, Input.gain("AD0", boss, third, Some("00"), Some(23.0)))->ignore
  run.log(200.0, Input.action("681A", boss, None))->ignore
  partial(run.tick(650.0).alerts, [{"messageKey": "avariceMarks"}])
  equal(run.tick(6100.0).alerts, [])
  run.log(7100.0, cast)->ignore
  partial(run.tick(13100.0).alerts, [{"messageKey": "flareLineStack"}])
  equal(run.failures, [])
})
