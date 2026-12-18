open FieldContentScenario
let log = HuntFixture.log
let boss: Input.actor = {id: "40000001", name: "Pkuucha"}
[
  ("9BB7", "outThenBehind", "info", 3000.0, "Out (then behind)", "밖으로 (그리고 뒤로)"),
  ("9BB8", "global.getBehind", "alert", 3000.0, "Get Behind", "뒤로 이동"),
  (
    "9B4D",
    "followJump",
    "info",
    3000.0,
    "Follow jump (then out => behind)",
    "돌진 따라가기 (그리고 밖 => 뒤로)",
  ),
  ("9B75", "outBehind", "alert", 6000.0, "Out => Behind", "밖 => 뒤로"),
  ("9B50", "global.aoe", "info", 10000.0, "AoE", "전체 공격"),
]->Array.forEach(((ability, key, severity, duration, en, ko)) =>
  checkAsync(
    "pkuucha",
    `preserves ${ability} timing, severity and bilingual display/speech`,
    async () => {
      let {registration} = runHunt("dt-hunt-pkuucha", [])
      let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
      equal(translatedMessage(i18n, key, Some({language: "en"})), Some(en))
      equal(translatedMessage(i18n, key, Some({language: "ko"})), Some(ko))
      ["Pkuucha", "프쿠차"]->Array.forEach(
        name => {
          let {current} = runHunt(
            "dt-hunt-pkuucha",
            [Replay.raw(log(2.0, 100.0, Input.cast(ability, {...boss, name}, None, None)))],
          )
          partial(
            current.alerts,
            [
              {
                "dueMs": 100.0,
                "messageKey": key,
                "speechKey": key,
                "severity": severity,
                "durationMs": duration,
              },
            ],
          )
        },
      )
      equal(
        runHunt(
          "dt-hunt-pkuucha",
          [Replay.raw(log(2.0, 100.0, Input.cast(ability, {...boss, name: "Other"}, None, None)))],
        ).current.alerts,
        [],
      )
    },
  )
)

["21", "22"]->Array.forEach(lineType =>
  check(
    "pkuucha",
    `delays the ${lineType} follow-up by 1.2 seconds without requiring combat or a timeline`,
    () => {
      let line = Input.action("9B75", boss, None)->String.replaceRegExp(/^21\|/, `${lineType}|`)
      let {frames, current} = runHunt(
        "dt-hunt-pkuucha",
        [
          Replay.raw(log(2.0, 100.0, line)),
          Replay.raw(Driver.wire(Input.tick(3.0, 1299.0))),
          Replay.raw(Driver.wire(Input.tick(4.0, 1300.0))),
        ],
      )
      equal(at(frames, 2).SessionFrame.alerts, [])
      partial(
        current.alerts,
        [
          {
            "dueMs": 1300.0,
            "messageKey": "global.getBehind",
            "speechKey": "global.getBehind",
            "severity": "alert",
            "durationMs": 3000.0,
          },
        ],
      )
      equal(current.structured, None)
    },
  )
)

check(
  "pkuucha",
  "discards the old boss's pending follow-up when another Pkuucha starts a cast",
  () => {
    let {current} = runHunt(
      "dt-hunt-pkuucha",
      [
        Replay.raw(log(2.0, 100.0, Input.action("9B75", boss, None))),
        Replay.raw(log(3.0, 200.0, Input.cast("9BB7", {...boss, id: "40000002"}, None, None))),
        Replay.raw(Driver.wire(Input.tick(4.0, 1300.0))),
      ],
    )
    equal(current.alerts, [])
  },
)
