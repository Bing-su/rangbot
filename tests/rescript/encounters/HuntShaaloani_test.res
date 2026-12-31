open FieldContentScenario
let log = HuntFixture.log
let sansheya: Input.actor = {id: "40000001", name: "산셰야"}
let keheni: Input.actor = {id: "40000002", name: "케헤니헤야메위"}
let yehehe: Input.actor = {id: "40000003", name: "예헤헤토와포"}
[
  ("9AB1", "global.rightThenLeft", 6700.0, "Right => Left", "오른쪽 => 왼쪽"),
  ("9AB2", "global.leftThenRight", 6700.0, "Left => Right", "왼쪽 => 오른쪽"),
  ("9979", "haloLeft", 7300.0, "Right => Left + In", "오른쪽 => 왼쪽 + 안"),
  ("997B", "haloRight", 7300.0, "Left => Right + In", "왼쪽 => 오른쪽 + 안"),
  ("997A", "veilLeft", 7300.0, "Right => Left + Out", "오른쪽 => 왼쪽 + 바깥"),
  ("997C", "veilRight", 7300.0, "Left => Right + Out", "왼쪽 => 오른쪽 + 바깥"),
]->Array.forEach(((id, key, durationMs, en, ko)) =>
  checkAsync("shaaloani", `announces Sansheya's ${id} sequence from the cast alone`, async () => {
    let {current, registration} = runHunt(
      "dt-hunt-sansheya",
      [Replay.raw(log(2.0, 100.0, Input.cast(id, sansheya, None, None)))],
    )
    partial(
      current.alerts,
      [
        {
          "messageKey": key,
          "speechKey": key,
          "severity": "alert",
          "durationMs": durationMs,
          "dueMs": 100.0,
        },
      ],
    )
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(translatedMessage(i18n, key, Some({language: "en"})), Some(en))
    equal(translatedMessage(i18n, key, Some({language: "ko"})), Some(ko))
  })
)

check("shaaloani", "announces the local player's upcoming pyretic exactly 3 seconds early", () => {
  let player: Input.actor = {id: "10000001", name: "Player One"}
  let other: Input.actor = {id: "10000002", name: "Player Two"}
  let {current, frames} = runHunt(
    "dt-hunt-sansheya",
    [
      Replay.raw({
        "kind": "playerSnapshot",
        "sequence": 2.0,
        "elapsedMs": 0.0,
        "playerId": player.id,
        "job": JobIds.jobIds.pld->Int.toFloat,
      }),
      Replay.raw(log(3.0, 100.0, Input.gain("102C", sansheya, other, Some("00"), Some(18.0)))),
      Replay.raw(log(4.0, 200.0, Input.gain("102C", sansheya, player, Some("00"), Some(18.25)))),
      Replay.raw(Driver.wire(Input.tick(5.0, 15449.0))),
      Replay.raw(Driver.wire(Input.tick(6.0, 15450.0))),
    ],
  )
  equal(at(frames, 4).SessionFrame.alerts, [])
  partial(
    current.alerts,
    [
      {
        "messageKey": "global.stopMoving",
        "severity": "alarm",
        "durationMs": 6000.0,
        "dueMs": 15450.0,
      },
    ],
  )
})

[
  ("871", "forward", "Forward", "앞"),
  ("872", "backward", "Backward", "뒤"),
  ("873", "left", "Left", "왼쪽"),
  ("874", "right", "Right", "오른쪽"),
]->Array.forEach(((effect, direction, en, ko)) =>
  checkAsync(
    "shaaloani",
    `announces Keheni's ${effect} march immediately and 4 seconds early`,
    async () => {
      let player: Input.actor = {id: "10000001", name: "Player One"}
      let {current, frames, registration} = runHunt(
        "dt-hunt-keheniheyamewi",
        [
          Replay.raw({
            "kind": "playerSnapshot",
            "sequence": 2.0,
            "elapsedMs": 0.0,
            "playerId": player.id,
            "job": JobIds.jobIds.pld->Int.toFloat,
          }),
          Replay.raw(log(3.0, 100.0, Input.gain(effect, keheni, player, Some("00"), Some(8.25)))),
          Replay.raw(Driver.wire(Input.tick(4.0, 4349.0))),
          Replay.raw(Driver.wire(Input.tick(5.0, 4350.0))),
        ],
      )
      partial(
        at(frames, 2).SessionFrame.alerts,
        [
          {
            "messageKey": "marchLater",
            "values": {"direction": direction},
            "severity": "info",
            "dueMs": 100.0,
          },
        ],
      )
      equal(at(frames, 3).SessionFrame.alerts, [])
      partial(
        current.alerts,
        [
          {
            "messageKey": "march",
            "values": {"direction": direction},
            "severity": "info",
            "dueMs": 4350.0,
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
      equal(
        translatedMessage(
          i18n,
          "marchLater",
          Some({language: "en", values: dict{"direction": ContentRuntime.Text(direction)}}),
        ),
        Some(`Forced March: ${en} (later)`),
      )
      equal(
        translatedMessage(
          i18n,
          "march",
          Some({language: "ko", values: dict{"direction": ContentRuntime.Text(direction)}}),
        ),
        Some(`강제이동: ${ko}`),
      )
    },
  )
)

[
  ("96E8", ["back", "left"], ["back", "right"]),
  ("96E9", ["front", "right"], ["front", "left"]),
  ("96EA", ["right", "left"], ["left", "right"]),
  ("96EB", ["left", "right"], ["right", "left"]),
]->Array.forEach(((ability, left, right)) =>
  check(
    "shaaloani",
    `consumes each Yehehe windup in order and keeps the ${ability} reminder on impact`,
    () => {
      let impact = Input.action(ability, yehehe, None)
      let {current, frames} = runHunt(
        "dt-hunt-yehehetoauapyo",
        [
          Replay.raw(log(2.0, 100.0, Input.gain("FBD", yehehe, yehehe, None, None))),
          Replay.raw(log(3.0, 200.0, Input.gain("FC0", yehehe, yehehe, None, None))),
          Replay.raw(log(4.0, 300.0, Input.cast(ability, yehehe, None, None))),
          Replay.raw(log(5.0, 1800.0, impact)),
          Replay.raw(Driver.wire(Input.tick(6.0, 2799.0))),
          Replay.raw(Driver.wire(Input.tick(7.0, 2800.0))),
          Replay.raw(log(8.0, 3000.0, Input.cast(ability, yehehe, None, None))),
        ],
      )
      partial(
        at(frames, 3).SessionFrame.alerts,
        [
          {
            "messageKey": "cleave",
            "values": {"first": at(left, 0), "second": at(left, 1)},
            "severity": "info",
            "durationMs": 6000.0,
          },
        ],
      )
      equal(at(frames, 5).SessionFrame.alerts, [])
      partial(
        at(frames, 6).SessionFrame.alerts,
        [{"messageKey": `side.${Driver.text(at(left, 1))}`, "dueMs": 2800.0}],
      )
      partial(
        current.alerts,
        [
          {
            "messageKey": "cleave",
            "values": {"first": at(right, 0), "second": at(right, 1)},
            "dueMs": 3000.0,
          },
        ],
      )
    },
  )
)

checkAsync(
  "shaaloani",
  "does not reuse the previous Yehehe direction when the next turn was missed",
  async () => {
    let {current, frames, registration} = runHunt(
      "dt-hunt-yehehetoauapyo",
      [
        Replay.raw(log(2.0, 100.0, Input.gain("FBF", yehehe, yehehe, None, None))),
        Replay.raw(log(3.0, 200.0, Input.cast("96EB", yehehe, None, None))),
        Replay.raw(log(4.0, 6200.0, Input.cast("96EB", yehehe, None, None))),
        Replay.raw(log(5.0, 7700.0, Input.action("96EB", yehehe, None))),
        Replay.raw(Driver.wire(Input.tick(6.0, 8700.0))),
      ],
    )
    partial(at(frames, 3).SessionFrame.alerts, [{"messageKey": "side.unknown", "dueMs": 6200.0}])
    equal(current.alerts, [])
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    let values = dict{"first": ContentRuntime.Text("back"), "second": ContentRuntime.Text("left")}
    equal(translatedMessage(i18n, "cleave", Some({language: "en", values})), Some("Back => Left"))
    equal(translatedMessage(i18n, "cleave", Some({language: "ko", values})), Some("뒤 => 왼쪽"))
  },
)

check("shaaloani", "drops only the removed march direction from a sequence", () => {
  let player: Input.actor = {id: "10000001", name: "Player One"}
  let {current, frames} = runHunt(
    "dt-hunt-keheniheyamewi",
    [
      Replay.raw({
        "kind": "playerSnapshot",
        "sequence": 2.0,
        "elapsedMs": 0.0,
        "playerId": player.id,
        "job": JobIds.jobIds.pld->Int.toFloat,
      }),
      Replay.raw(log(3.0, 100.0, Input.gain("871", keheni, player, Some("00"), Some(8.0)))),
      Replay.raw(log(4.0, 200.0, Input.gain("872", keheni, player, Some("00"), Some(10.0)))),
      Replay.raw(
        log(
          5.0,
          300.0,
          "StatusRemove 1E:871:Effect:0.00:40000002:케헤니헤야메위:10000001:Player One:00:50000:50000",
        ),
      ),
      Replay.raw(Driver.wire(Input.tick(6.0, 4100.0))),
      Replay.raw(Driver.wire(Input.tick(7.0, 6200.0))),
    ],
  )
  partial(
    at(frames, 2).SessionFrame.alerts,
    [{"messageKey": "marchLater", "values": {"direction": "forward"}}],
  )
  equal(at(frames, 5).SessionFrame.alerts, [])
  partial(current.alerts, [{"messageKey": "march", "values": {"direction": "backward"}}])
})

check("shaaloani", "a late Spit Tail row cannot trigger the next turn early", () => {
  let (first, late) = Input.twoTargetRows("96EB", yehehe, "0022")
  let {current} = runHunt(
    "dt-hunt-yehehetoauapyo",
    [
      Replay.raw(log(2.0, 100.0, Input.gain("FBD", yehehe, yehehe, None, None))),
      Replay.raw(log(3.0, 200.0, Input.gain("FC0", yehehe, yehehe, None, None))),
      Replay.raw(log(4.0, 300.0, Input.cast("96EB", yehehe, None, None))),
      Replay.raw(log(5.0, 1800.0, first)),
      Replay.raw(Driver.wire(Input.tick(6.0, 2800.0))),
      Replay.raw(log(7.0, 3000.0, Input.cast("96EB", yehehe, None, None))),
      Replay.raw(log(8.0, 3050.0, late)),
      Replay.raw(Driver.wire(Input.tick(9.0, 4050.0))),
    ],
  )
  equal(current.alerts, [])
})

check("shaaloani", "Spit Tail captures the matching side before the next cast", () => {
  let {frames, current} = runHunt(
    "dt-hunt-yehehetoauapyo",
    [
      Replay.raw(log(2.0, 100.0, Input.gain("FBD", yehehe, yehehe, None, None))),
      Replay.raw(log(3.0, 200.0, Input.gain("FC0", yehehe, yehehe, None, None))),
      Replay.raw(log(4.0, 300.0, Input.cast("96EB", yehehe, None, None))),
      Replay.raw(log(5.0, 400.0, Input.action("96EA", yehehe, None))),
      Replay.raw(log(6.0, 500.0, Input.action("96EB", yehehe, None))),
      Replay.raw(log(7.0, 600.0, Input.cast("96EB", yehehe, None, None))),
      Replay.raw(Driver.wire(Input.tick(8.0, 1500.0))),
      Replay.raw(log(9.0, 1600.0, Input.action("96EB", yehehe, Some({actionSequence: "0002"})))),
      Replay.raw(Driver.wire(Input.tick(10.0, 2600.0))),
    ],
  )
  partial(at(frames, 7).SessionFrame.alerts, [{"messageKey": "side.right", "dueMs": 1500.0}])
  partial(current.alerts, [{"messageKey": "side.left", "dueMs": 2600.0}])
})

check("shaaloani", "a missed Spit Tail impact still spends its windup at cast time", () => {
  let {current} = runHunt(
    "dt-hunt-yehehetoauapyo",
    [
      Replay.raw(log(2.0, 100.0, Input.gain("FBF", yehehe, yehehe, None, None))),
      Replay.raw(log(3.0, 200.0, Input.gain("FBE", yehehe, yehehe, None, None))),
      Replay.raw(log(4.0, 300.0, Input.cast("96EB", yehehe, None, None))),
      Replay.raw(log(5.0, 3000.0, Input.cast("96EB", yehehe, None, None))),
      Replay.raw(log(6.0, 4000.0, Input.action("96EB", yehehe, None))),
      Replay.raw(Driver.wire(Input.tick(7.0, 5000.0))),
    ],
  )
  partial(current.alerts, [{"messageKey": "side.left", "dueMs": 5000.0}])
})
