open FieldContentScenario
let log = HuntFixture.log
let boss: Input.actor = {id: "40000001", name: "Mica the Magical Mu"}
check("mica", "suppresses repeated puddle casts for exactly one second", () => {
  let line = Input.cast("972F", boss, None, None)
  let {frames, current} = runHunt(
    "dt-fate-mica",
    [
      Replay.raw(log(2.0, 100.0, line)),
      Replay.raw(log(3.0, 1099.0, line)),
      Replay.raw(log(4.0, 1100.0, line)),
    ],
  )
  partial(at(frames, 1).SessionFrame.alerts, [{"messageKey": "dodgePuddles", "dueMs": 100.0}])
  equal(at(frames, 2).SessionFrame.alerts, [])
  partial(current.alerts, [{"messageKey": "dodgePuddles", "dueMs": 1100.0}])
})

[
  ("9732", "global.aoe", "info", "AoE", "전체 공격"),
  ("972F", "dodgePuddles", "alert", "Dodge puddles", "장판 피하기"),
  ("972B", "inThenOut", "info", "In => Out", "안으로 => 밖으로"),
  ("9728", "outThenIn", "info", "Out => In", "밖으로 => 안으로"),
  (
    "9725",
    "proteanTwice",
    "info",
    "Protean x2 (avoid => move into first cleaves)",
    "부채꼴 2번 (피하고 => 첫 부채꼴 자리로)",
  ),
]->Array.forEach(((ability, key, severity, en, ko)) =>
  checkAsync(
    "mica",
    `preserves cast ${ability} severity, timing, bilingual display and speech`,
    async () => {
      let {registration} = runHunt("dt-fate-mica", [])
      let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
      equal(translatedMessage(i18n, key, Some({language: "en"})), Some(en))
      equal(translatedMessage(i18n, key, Some({language: "ko"})), Some(ko))
      ["Mica the Magical Mu", "마술다람쥐 마이카"]->Array.forEach(
        name => {
          let {current} = runHunt(
            "dt-fate-mica",
            [Replay.raw(log(2.0, 100.0, Input.cast(ability, {...boss, name}, None, None)))],
          )
          partial(
            current.alerts,
            [
              {
                "messageKey": key,
                "speechKey": key,
                "severity": severity,
                "dueMs": 100.0,
                "durationMs": 3000.0,
              },
            ],
          )
        },
      )
      equal(
        runHunt(
          "dt-fate-mica",
          [Replay.raw(log(2.0, 100.0, Input.cast(ability, {...boss, name: "Other"}, None, None)))],
        ).current.alerts,
        [],
      )
    },
  )
)

[("972D", "global.getOut"), ("972A", "global.getIn"), ("9727", "global.move")]->Array.forEach(((
  ability,
  key,
)) =>
  check(
    "mica",
    `accepts both action packet types and suppresses ${ability} across them for one second`,
    () => {
      let single = Input.action(ability, boss, None)
      let multiple = single->String.replaceRegExp(/^21\|/, "22|")
      let {frames, current} = runHunt(
        "dt-fate-mica",
        [
          Replay.raw(log(2.0, 100.0, multiple)),
          Replay.raw(log(3.0, 1099.0, Input.action(ability, boss, None))),
          Replay.raw(log(4.0, 1100.0, single)),
          Replay.raw(log(5.0, 1100.0, Input.action(ability, boss, None))),
        ],
      )
      partial(
        at(frames, 1).SessionFrame.alerts,
        [
          {
            "messageKey": key,
            "speechKey": key,
            "dueMs": 100.0,
            "severity": "alert",
            "durationMs": 3000.0,
          },
        ],
      )
      equal(at(frames, 2).SessionFrame.alerts, [])
      equal(at(frames, 3).SessionFrame.alerts, [])
      partial(current.alerts, [{"messageKey": key, "dueMs": 1100.0}])
    },
  )
)

[
  ("19", "10000001", "global.tankCleaveOnYou"),
  ("19", "10000002", "global.tankCleave"),
  ("36", "10000002", "global.tankCleave"),
  ("24", "10000002", "global.avoidTankCleave"),
  ("25", "10000001", "global.tankCleaveOnYou"),
]->Array.forEach(((job, targetId, key)) =>
  check("mica", `selects the cleave instruction for job ${job} and target ${targetId}`, () => {
    let line = Input.cast("9731", boss, Some({id: targetId, name: "Player"}), None)
    let {frames, current} = runHunt(
      "dt-fate-mica",
      [
        Replay.raw(log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
        Replay.raw(
          log(
            3.0,
            0.0,
            `PlayerStats 0C:${job}:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6`,
          ),
        ),
        Replay.raw(log(4.0, 100.0, line)),
        Replay.raw(log(5.0, 1099.0, line)),
        Replay.raw(log(6.0, 1100.0, line)),
      ],
    )
    partial(
      at(frames, 3).SessionFrame.alerts,
      [
        {
          "messageKey": key,
          "speechKey": key,
          "severity": "info",
          "dueMs": 100.0,
          "durationMs": 3000.0,
        },
      ],
    )
    equal(at(frames, 4).SessionFrame.alerts, [])
    partial(current.alerts, [{"messageKey": key, "dueMs": 1100.0}])
  })
)
