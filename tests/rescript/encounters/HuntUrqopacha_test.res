open FieldContentScenario
let log = HuntFixture.log
let player: Input.actor = {id: "10000001", name: "Player One"}
let nechuciho: Input.actor = {id: "40000001", name: "네추키호"}
let queenHawk: Input.actor = {id: "40000002", name: "여왕매벌"}
let kirlirger: Input.actor = {id: "40000003", name: "혐오스러운 키리게"}
let playerSnapshot = job =>
  {"kind": "playerSnapshot", "sequence": 2.0, "elapsedMs": 0.0, "playerId": player.id, "job": job}
[
  ("9A45", "behind", Some("global.goFront"), 4100.0),
  ("9A46", "right", Some("whisper.leftThenFront"), 2100.0),
  ("9A47", "front", None, 0.0),
]->Array.forEach(((ability, direction, key, delay)) =>
  check("urqopacha", `uses the observed ${ability} cleave order and impact deadline`, () => {
    let impact = Input.action("9A48", nechuciho, None)
    let {frames, current} = runHunt(
      "dt-hunt-nechuciho",
      [
        Replay.raw(log(2.0, 100.0, Input.cast(ability, nechuciho, None, None))),
        Replay.raw(log(3.0, 200.0, Input.cast("9A48", nechuciho, None, None))),
        Replay.raw(log(4.0, 1700.0, impact)),
        Replay.raw(log(5.0, 1800.0, impact->String.replaceRegExp(/^21\|/, "22|"))),
        Replay.raw(Driver.wire(Input.tick(6.0, 1699.0 +. max(delay, 102.0)))),
        Replay.raw(Driver.wire(Input.tick(7.0, 1700.0 +. max(delay, 102.0)))),
        Replay.raw(Driver.wire(Input.tick(8.0, 1810.0 +. max(delay, 102.0)))),
      ],
    )
    partial(
      at(frames, 2).SessionFrame.alerts,
      [
        {
          "messageKey": `whisper.${direction}`,
          "severity": "info",
          "durationMs": 14000.0,
          "dueMs": 200.0,
        },
      ],
    )
    equal(at(frames, 5).SessionFrame.alerts, [])
    let delivered =
      at(frames, 6).SessionFrame.alerts->Array.map(({messageKey, dueMs}) => (messageKey, dueMs))
    equal(delivered, key->Option.mapOr([], key => [(key, 1700.0 +. delay)]))
    equal(current.alerts, [])
  })
)

checkAsync(
  "urqopacha",
  "falls back after mid-fight entry or replacement by a new Nechuciho",
  async () => {
    let replacement = {...nechuciho, id: "40000004"}
    let {current, frames, registration} = runHunt(
      "dt-hunt-nechuciho",
      [
        Replay.raw(log(2.0, 100.0, Input.cast("9A48", nechuciho, None, None))),
        Replay.raw(log(3.0, 200.0, Input.cast("9A45", nechuciho, None, None))),
        Replay.raw(log(4.0, 300.0, Input.cast("9A48", replacement, None, None))),
      ],
    )
    partial(at(frames, 1).SessionFrame.alerts, [{"messageKey": "whisper.unknown", "dueMs": 100.0}])
    partial(current.alerts, [{"messageKey": "whisper.unknown", "dueMs": 300.0}])
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(
      translatedMessage(i18n, "whisper.unknown", Some({language: "en"})),
      Some("Dodge cleaves x4"),
    )
    equal(
      translatedMessage(i18n, "whisper.unknown", Some({language: "ko"})),
      Some("장판 피하기 x4"),
    )
  },
)

[false, true]->Array.forEach(previousImpact =>
  check(
    "urqopacha",
    `never reuses an earlier Whisper order (previous impact seen ${Driver.text(previousImpact)})`,
    () => {
      let impact = Input.action("9A48", nechuciho, None)
      let opening = [
        Replay.raw(log(2.0, 100.0, Input.cast("9A45", nechuciho, None, None))),
        Replay.raw(log(3.0, 200.0, Input.cast("9A48", nechuciho, None, None))),
      ]
      let prior = previousImpact
        ? [Replay.raw(log(4.0, 1700.0, impact)), Replay.raw(Input.tick(5.0, 5800.0))]
        : []
      let later = [
        Replay.raw(log(6.0, 30000.0, Input.cast("9A48", nechuciho, None, None))),
        Replay.raw(log(7.0, 32000.0, Input.action("9A48", nechuciho, None))),
        Replay.raw(Input.tick(8.0, 36100.0)),
      ]
      let {frames} = runHunt("dt-hunt-nechuciho", opening->Array.concat(prior)->Array.concat(later))
      let final = frames->Array.slice(~start=-3)
      let (secondCast, secondImpact, afterReminder) = (at(final, 0), at(final, 1), at(final, 2))
      partial(secondCast.SessionFrame.alerts, [{"messageKey": "whisper.unknown", "dueMs": 30000.0}])
      equal(secondImpact.SessionFrame.alerts, [])
      equal(afterReminder.SessionFrame.alerts, [])
    },
  )
)

[(JobIds.jobIds.pld->Int.toFloat, true), (JobIds.jobIds.mnk->Int.toFloat, false)]->Array.forEach(((
  job,
  permitted,
)) =>
  check(
    "urqopacha",
    `limits the death sentence interrupt to capable jobs (${Driver.text(job)})`,
    () => {
      let {current} = runHunt(
        "dt-hunt-nechuciho",
        [
          Replay.raw(playerSnapshot(job)),
          Replay.raw(log(3.0, 100.0, Input.cast("9A44", nechuciho, None, None))),
        ],
      )
      equal(
        current.alerts->Array.map(({messageKey}) => messageKey),
        permitted ? ["global.interruptTarget"] : [],
      )
    },
  )
)

[
  ("871", "forward", "Forced March: Forward", "강제이동: 앞"),
  ("872", "backward", "Forced March: Backward", "강제이동: 뒤"),
  ("873", "left", "Forced March: Left", "강제이동: 왼쪽"),
  ("874", "right", "Forced March: Right", "강제이동: 오른쪽"),
]->Array.forEach(((effect, dir, en, ko)) =>
  checkAsync(
    "urqopacha",
    `announces Queen Hawk's ${effect} status only on the local player`,
    async () => {
      let {frames, current, registration} = runHunt(
        "dt-hunt-queen-hawk",
        [
          Replay.raw(playerSnapshot(JobIds.jobIds.pld->Int.toFloat)),
          Replay.raw(log(3.0, 100.0, Input.gain(effect, nechuciho, player, None, None))),
          Replay.raw(
            log(
              4.0,
              200.0,
              Input.gain(effect, queenHawk, {id: "10000002", name: "Other Player"}, None, None),
            ),
          ),
          Replay.raw(log(5.0, 300.0, Input.gain(effect, queenHawk, player, None, None))),
        ],
      )
      let key = `march.${dir}`
      equal(at(frames, 2).SessionFrame.alerts, [])
      equal(at(frames, 3).SessionFrame.alerts, [])
      partial(
        current.alerts,
        [
          {
            "messageKey": key,
            "speechKey": key,
            "severity": "info",
            "durationMs": 8000.0,
            "dueMs": 300.0,
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
      equal(translatedMessage(i18n, key, Some({language: "en"})), Some(en))
      equal(translatedMessage(i18n, key, Some({language: "ko"})), Some(ko))
    },
  )
)

[
  ("global.getOut", ["9A28", "9A23", "9A3C"]),
  ("global.getUnder", ["9A29", "9BC3", "9A27"]),
  ("global.getBehind", ["9A2A", "9A31", "9A72"]),
  ("global.goFront", ["9A2B", "9BC5", "9A35"]),
]->Array.forEach(((key, abilities)) =>
  check("urqopacha", `recovers Kirlirger's ${key} without earlier accord casts`, () => {
    abilities->Array.forEach(
      ability => {
        let {current} = runHunt(
          "dt-hunt-kirlirger",
          [Replay.raw(log(2.0, 100.0, Input.cast(ability, kirlirger, None, None)))],
        )
        partial(current.alerts, [{"messageKey": key, "severity": "alert", "dueMs": 100.0}])
      },
    )
  })
)

check("urqopacha", "a late Whisper target cannot consume the next order", () => {
  let hit = index =>
    Input.action(
      "9A48",
      nechuciho,
      Some({actionSequence: "AA", targetIndex: index, targetCount: 2.0}),
    )
  let {current} = runHunt(
    "dt-hunt-nechuciho",
    [
      Replay.raw(log(2.0, 100.0, Input.cast("9A45", nechuciho, None, None))),
      Replay.raw(log(3.0, 200.0, Input.cast("9A48", nechuciho, None, None))),
      Replay.raw(log(4.0, 1700.0, hit(0.0))),
      Replay.raw(log(5.0, 29000.0, Input.cast("9A46", nechuciho, None, None))),
      Replay.raw(log(6.0, 29100.0, hit(1.0))),
      Replay.raw(log(7.0, 30000.0, Input.cast("9A48", nechuciho, None, None))),
    ],
  )
  partial(current.alerts, [{"messageKey": "whisper.right"}])
})

check("urqopacha", "a pending reminder leaves the next whisper intact", () => {
  let {frames, current} = runHunt(
    "dt-hunt-nechuciho",
    [
      Replay.raw(log(2.0, 100.0, Input.cast("9A45", nechuciho, None, None))),
      Replay.raw(log(3.0, 200.0, Input.cast("9A48", nechuciho, None, None))),
      Replay.raw(log(4.0, 300.0, Input.action("9A48", nechuciho, None))),
      Replay.raw(log(5.0, 400.0, Input.cast("9A46", nechuciho, None, None))),
      Replay.raw(Driver.wire(Input.tick(6.0, 4400.0))),
      Replay.raw(log(7.0, 4500.0, Input.cast("9A48", nechuciho, None, None))),
    ],
  )
  partial(at(frames, 5).SessionFrame.alerts, [{"messageKey": "global.goFront"}])
  partial(current.alerts, [{"messageKey": "whisper.right"}])
})

check("urqopacha", "impact consumes the latest order even without its combo cast", () => {
  let {frames, current} = runHunt(
    "dt-hunt-nechuciho",
    [
      Replay.raw(log(2.0, 100.0, Input.cast("9A45", nechuciho, None, None))),
      Replay.raw(log(3.0, 200.0, Input.cast("9A48", nechuciho, None, None))),
      Replay.raw(log(4.0, 300.0, Input.cast("9A46", nechuciho, None, None))),
      Replay.raw(log(5.0, 400.0, Input.action("9A48", nechuciho, None))),
      Replay.raw(log(6.0, 500.0, Input.cast("9A48", nechuciho, None, None))),
      Replay.raw(Driver.wire(Input.tick(7.0, 2500.0))),
    ],
  )
  partial(at(frames, 5).SessionFrame.alerts, [{"messageKey": "whisper.unknown"}])
  partial(current.alerts, [{"messageKey": "whisper.leftThenFront"}])
})

check("urqopacha", "a repeated combo without an order drops the previous reminder", () => {
  let {frames, current} = runHunt(
    "dt-hunt-nechuciho",
    [
      Replay.raw(log(2.0, 100.0, Input.cast("9A45", nechuciho, None, None))),
      Replay.raw(log(3.0, 200.0, Input.cast("9A48", nechuciho, None, None))),
      Replay.raw(log(4.0, 300.0, Input.cast("9A48", nechuciho, None, None))),
      Replay.raw(log(5.0, 400.0, Input.action("9A48", nechuciho, None))),
      Replay.raw(Driver.wire(Input.tick(6.0, 4500.0))),
    ],
  )
  partial(at(frames, 3).SessionFrame.alerts, [{"messageKey": "whisper.unknown"}])
  equal(current.alerts, [])
})
