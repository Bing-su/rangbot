open FieldContentScenario
let log = HuntFixture.log
let gain = HuntFixture.gain
let boss: Input.actor = {id: "40000001", name: "Arch Aethereater"}
let cast = (sequence, time, ability, ~source=boss, ()) =>
  log(sequence, time, Input.cast(ability, source, None, None))
["9A57", "9A58", "9B9F", "9BA0"]->Array.forEach(ability =>
  checkAsync("ss-rank", `preserves the source SS AoE callout for ${ability}`, async () => {
    let {current, registration} = runHunt(
      "dt-hunt-arch-aethereater",
      [Replay.raw(cast(2.0, 100.0, ability, ()))],
    )
    let instance = await ContentRuntime.createI18n("en", registration.catalogs)
    partial(
      current.alerts,
      [
        {
          "messageKey": "global.aoe",
          "dueMs": 100.0,
          "severity": "info",
          "durationMs": 3000.0,
          "speechKey": "global.aoe",
        },
      ],
    )
    equal(current.contentFailures, [])
    equal(translatedMessage(instance, "global.aoe", Some({language: "en"})), Some("AoE"))
    equal(translatedMessage(instance, "global.aoe", Some({language: "ko"})), Some("전체 공격"))
  })
)

check(
  "ss-rank",
  "uses SS personal-effect delays and original suppression without requiring player combat",
  () => {
    let {frames, current, registration} = runHunt(
      "dt-hunt-arch-aethereater",
      [
        Replay.raw(log(2.0, 1.0, "ChangePrimaryPlayer 02:10FF0001:Player")),
        Replay.raw(gain(3.0, 100.0, "102D", "10FF0001", 5.0)),
        Replay.raw(gain(4.0, 1500.0, "102D", "10FF0001", 1.0)),
        Replay.raw({"kind": "tick", "sequence": 5.0, "elapsedMs": 2100.0}),
      ],
    )
    equal(registration.zoneIds->Array.length, 6)
    partial(
      frames->Array.flatMap(frame => frame.alerts),
      [
        {
          "dueMs": 2100.0,
          "messageKey": "global.stopMoving",
          "speechKey": "global.stopMoving",
          "severity": "alarm",
          "durationMs": 3000.0,
        },
      ],
    )
    equal(current.world.combat, None)
  },
)

[
  ("9A5C", "awayFromFront", 3000.0, "Away From Front", "대상 전방 피하기"),
  ("9B96", "global.getUnder", 3000.0, "Get Under", "대상 아래로"),
  ("9B9D", "global.getOut", 3000.0, "Out", "밖으로"),
  ("9A53", "rightUnder", 7500.0, "Right => Get Under", "오른쪽 => 보스 아래로"),
  ("9A56", "leftUnder", 7500.0, "Left => Get Under", "왼쪽 => 보스 아래로"),
  ("9A54", "leftOut", 7500.0, "Left => Out", "왼쪽 => 밖으로"),
  ("9A55", "rightOut", 7500.0, "Right => Out", "오른쪽 => 밖으로"),
]->Array.forEach(((ability, key, duration, en, ko)) =>
  checkAsync("ss-rank", `preserves ${ability} bilingual callout timing and duration`, async () => {
    let {registration} = runHunt("dt-hunt-arch-aethereater", [])
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(translatedMessage(i18n, key, Some({language: "en"})), Some(en))
    equal(translatedMessage(i18n, key, Some({language: "ko"})), Some(ko))
    ["Arch Aethereater", "크리스탈라이저 군주"]->Array.forEach(
      name => {
        let {current} = runHunt(
          "dt-hunt-arch-aethereater",
          [Replay.raw(cast(2.0, 100.0, ability, ~source={...boss, name}, ()))],
        )
        partial(
          current.alerts,
          [
            {
              "messageKey": key,
              "speechKey": key,
              "severity": "alert",
              "dueMs": 100.0,
              "durationMs": duration,
            },
          ],
        )
      },
    )
    equal(
      runHunt(
        "dt-hunt-arch-aethereater",
        [Replay.raw(cast(2.0, 100.0, ability, ~source={...boss, name: "Other"}, ()))],
      ).current.alerts,
      [],
    )
  })
)

[
  ("10000001", "Player", "global.stackOnYou"),
  ("10000002", "Other", "global.stackOnPlayer"),
  ("E0000000", "", "global.stackMarker"),
]->Array.forEach(((id, name, key)) =>
  check("ss-rank", `announces Obliterate for target ${id}`, () => {
    let {current} = runHunt(
      "dt-hunt-arch-aethereater",
      [
        Replay.raw(log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
        Replay.raw(log(3.0, 100.0, Input.cast("9A5B", boss, Some({id, name}), None))),
      ],
    )
    partial(
      current.alerts,
      [
        {
          "messageKey": key,
          "speechKey": key,
          "severity": "alert",
          "dueMs": 100.0,
          "durationMs": 3000.0,
        },
      ],
    )
  })
)

[("102D", "global.stopMoving", "alarm"), ("102E", "frozen", "info")]->Array.forEach(((
  effect,
  key,
  severity,
)) =>
  check(
    "ss-rank",
    `warns three seconds before ${effect} expires and allows the next application after suppression`,
    () => {
      let {frames, current} = runHunt(
        "dt-hunt-arch-aethereater",
        [
          Replay.raw(log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
          Replay.raw(gain(3.0, 100.0, effect, "10000002", 5.0)),
          Replay.raw(gain(4.0, 100.0, effect, "10000001", 5.0)),
          Replay.raw(Driver.wire(Input.tick(5.0, 2099.0))),
          Replay.raw(Driver.wire(Input.tick(6.0, 2100.0))),
          Replay.raw(gain(7.0, 5099.0, effect, "10000001", 3.0)),
          Replay.raw(gain(8.0, 5100.0, effect, "10000001", 3.0)),
        ],
      )
      equal(at(frames, 4).SessionFrame.alerts, [])
      partial(
        at(frames, 5).SessionFrame.alerts,
        [
          {
            "messageKey": key,
            "speechKey": key,
            "severity": severity,
            "dueMs": 2100.0,
            "durationMs": 3000.0,
          },
        ],
      )
      equal(at(frames, 6).SessionFrame.alerts, [])
      partial(current.alerts, [{"messageKey": key, "dueMs": 5100.0}])
    },
  )
)

check("ss-rank", "cancels pending personal reminders when the observed boss is replaced", () => {
  let {current} = runHunt(
    "dt-hunt-arch-aethereater",
    [
      Replay.raw(log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
      Replay.raw(cast(3.0, 0.0, "9A57", ())),
      Replay.raw(gain(4.0, 100.0, "102D", "10000001", 5.0)),
      Replay.raw(cast(5.0, 200.0, "9A57", ~source={...boss, id: "40000002"}, ())),
      Replay.raw(Driver.wire(Input.tick(6.0, 2100.0))),
    ],
  )
  equal(current.alerts, [])
})

["102D", "102E"]->Array.forEach(effect =>
  check("ss-rank", `skips a removed ${effect} even after a duplicate gain`, () => {
    let {current} = runHunt(
      "dt-hunt-arch-aethereater",
      [
        Replay.raw(log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
        Replay.raw(gain(3.0, 100.0, effect, "10000001", 8.0)),
        Replay.raw(gain(4.0, 1100.0, effect, "10000001", 7.0)),
        Replay.raw(
          log(
            5.0,
            2100.0,
            `StatusRemove 1E:${effect}:Effect:0.00:40000001:Boss:10000001:Target:00:50000:50000`,
          ),
        ),
        Replay.raw(Driver.wire(Input.tick(6.0, 5100.0))),
      ],
    )
    equal(current.alerts, [])
  })
)
