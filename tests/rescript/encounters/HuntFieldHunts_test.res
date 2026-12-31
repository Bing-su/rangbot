open FieldContentScenario
let log = HuntFixture.log
let actor = (name, ~id="40000001", ()): Input.actor => {id, name}
let cast = (sequence, time, ability, name, ~id=?, ()) =>
  log(sequence, time, Input.cast(ability, actor(name, ~id?, ()), None, None))

check("field-hunts", "registers each cast hunt in its expected zone", () => {
  equal(registration("dt-hunt-starcrier").zoneIds, ["4A5"])
  equal(registration("dt-hunt-neyoozoteel").zoneIds, ["4A5"])
  equal(registration("dt-hunt-cats-eye").zoneIds, ["4A8"])
})

[
  (
    "starcrier",
    "환황조",
    "90AE",
    "global.outOfMelee",
    "alert",
    3000.0,
    "Out of Melee",
    "근접범위 밖으로",
  ),
  ("starcrier", "환황조", "90AF", "global.getIn", "alert", 3000.0, "In", "안으로"),
  ("starcrier", "환황조", "912B", "global.aoe", "info", 3000.0, "AoE", "전체 공격"),
  (
    "starcrier",
    "환황조",
    "91B9",
    "global.awayFromFront",
    "alert",
    3000.0,
    "Away From Front",
    "대상 전방 피하기",
  ),
  (
    "neyoozoteel",
    "네요조텔",
    "91BC",
    "global.awayFromFront",
    "alert",
    3000.0,
    "Away From Front",
    "대상 전방 피하기",
  ),
  (
    "neyoozoteel",
    "네요조텔",
    "91BB",
    "stackThenAway",
    "info",
    3000.0,
    "Stack => Away From Front",
    "쉐어 => 보스 전방 피하기",
  ),
  ("cats-eye", "캣츠아이", "9BCF", "global.aoe", "info", 3000.0, "AoE", "전체 공격"),
  (
    "cats-eye",
    "캣츠아이",
    "966E",
    "faceAwayLanding",
    "alert",
    7500.0,
    "Face away from landing marker",
    "바닥징 뒤돌기",
  ),
  (
    "cats-eye",
    "캣츠아이",
    "966F",
    "faceTowardLanding",
    "alert",
    7500.0,
    "Face toward landing marker",
    "바닥징 쳐다보기",
  ),
  (
    "cats-eye",
    "캣츠아이",
    "9673",
    "stackAway",
    "alert",
    3000.0,
    "Stack (face away from target)",
    "쉐어 (대상에게서 뒤돌기)",
  ),
  (
    "cats-eye",
    "캣츠아이",
    "9AF4",
    "stackToward",
    "alert",
    3000.0,
    "Stack (face toward target)",
    "쉐어 (대상 바라보기)",
  ),
]->Array.forEach(((id, name, ability, key, severity, durationMs, en, ko)) =>
  checkAsync(
    "field-hunts",
    `preserves ${id} cast ${name} ${ability} with bilingual display and speech`,
    async () => {
      let {current, registration} = runHunt(
        `dt-hunt-${id}`,
        [Replay.raw(cast(2.0, 100.0, ability, name, ()))],
      )
      partial(
        current.alerts,
        [
          {
            "messageKey": key,
            "speechKey": key,
            "severity": severity,
            "durationMs": durationMs,
            "dueMs": 100.0,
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
  ("9200", "global.goFront", "21"),
  ("9201", "global.goRight", "22"),
  ("9202", "global.goLeft", "21"),
  ("9203", "global.getBehind", "22"),
]->Array.forEach(((ability, key, wire)) =>
  check("field-hunts", `keeps the ${ability} Omen warning on impact`, () => {
    let outcome =
      Input.action(ability, actor("Neyoozoteel", ()), None)->String.replaceRegExp(
        /^21\|/,
        `${wire}|`,
      )
    let {frames, current} = runHunt(
      "dt-hunt-neyoozoteel",
      [
        Replay.raw(cast(2.0, 100.0, ability, "Neyoozoteel", ())),
        Replay.raw(log(3.0, 250.0, outcome)),
      ],
    )
    equal(at(frames, 1).SessionFrame.alerts, [])
    partial(current.alerts, [{"messageKey": key, "durationMs": 19000.0, "dueMs": 250.0}])
  })
)

[
  ("9639", ("out", "in", "cardinals"), "Out => In => Cardinals"),
  ("963A", ("out", "in", "cardinals"), "Out => In => Cardinals"),
  ("963B", ("cardinals", "in", "out"), "Cardinals => In => Out"),
  ("963C", ("cardinals", "in", "out"), "Cardinals => In => Out"),
]->Array.forEach(((ability, (first, second, third), en)) =>
  checkAsync("field-hunts", `uses the observed model sequence for Sally's ${ability}`, async () => {
    let boss = "청소부 샐리"
    let {frames, registration} = runHunt(
      "dt-hunt-sally",
      [
        Replay.raw(cast(2.0, 100.0, "9636", boss, ())),
        Replay.raw(cast(3.0, 200.0, "9637", boss, ())),
        Replay.raw(cast(4.0, 300.0, "9638", boss, ())),
        Replay.raw(cast(5.0, 400.0, ability, boss, ())),
        Replay.raw(cast(6.0, 500.0, ability, boss, ())),
      ],
    )
    let alert = at(at(frames, 4).SessionFrame.alerts, 0)
    partial(
      alert,
      {
        "messageKey": "modelSequence",
        "speechKey": "modelSequence",
        "severity": "info",
        "durationMs": 12000.0,
        "values": {"first": first, "second": second, "third": third},
      },
    )
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(
      translatedMessage(
        i18n,
        "modelSequence",
        Some({language: "en", values: ?renderValues(alert)}),
      ),
      Some(en),
    )
    let parts = dict{"out": "밖으로", "in": "안으로", "cardinals": "십자방향"}
    let translatedPart = key => parts->Dict.get(key)->Option.getOrThrow
    equal(
      translatedMessage(
        i18n,
        "modelSequence",
        Some({language: "ko", values: ?renderValues(alert)}),
      ),
      Some(
        [translatedPart(first), translatedPart(second), translatedPart(third)]->Array.join(" => "),
      ),
    )
    equal(at(frames, 5).SessionFrame.alerts, [])
  })
)

let rainYell = (sequence, time, yell, ~id="40000001", ()) =>
  log(sequence, time, `266 10A:${Driver.text(id)}:3482:${yell}`)
[
  ("4538", "in", "out", "behind"),
  ("4539", "out", "in", "behind"),
  ("453A", "behind", "in", "out"),
  ("453B", "in", "behind", "out"),
  ("453C", "behind", "out", "in"),
  ("453D", "out", "behind", "in"),
  ("4546", "out", "behind", "out"),
  ("4581", "in", "in", "out"),
]->Array.forEach(((yell, first, second, third)) =>
  check("field-hunts", `uses Raintriller yell ${yell} arriving after cast start`, () => {
    let {frames, current} = runHunt(
      "dt-hunt-raintriller",
      [
        Replay.raw(cast(2.0, 100.0, "9B45", "빗물흥얼이", ())),
        Replay.raw(rainYell(3.0, 140.0, yell, ())),
        Replay.raw(Driver.wire(Input.tick(4.0, 599.0))),
        Replay.raw(Driver.wire(Input.tick(5.0, 600.0))),
      ],
    )
    equal(at(frames, 3).SessionFrame.alerts, [])
    partial(
      current.alerts,
      [
        {
          "messageKey": "songSequence",
          "speechKey": "songSequence",
          "dueMs": 600.0,
          "durationMs": 14500.0,
          "values": {"first": first, "second": second, "third": third},
        },
      ],
    )
  })
)

check("field-hunts", "uses only song evidence from the current Raintriller", () => {
  let {current} = runHunt(
    "dt-hunt-raintriller",
    [
      Replay.raw(rainYell(2.0, 100.0, "4538", ())),
      Replay.raw(cast(3.0, 200.0, "9B45", "The Raintriller", ~id="40000002", ())),
      Replay.raw(Driver.wire(Input.tick(4.0, 700.0))),
    ],
  )
  partial(current.alerts, [{"messageKey": "songUnknown", "dueMs": 700.0}])
})

[
  ("871", "874", 8.0, 12.0, "forward", "right"),
  ("872", "873", 8.75, 12.25, "backward", "left"),
]->Array.forEach(((firstId, sideId, firstSeconds, sideSeconds, first, side)) =>
  check(
    "field-hunts",
    `retains Ihnuxokiy's ${first} and ${side} movement deadlines and consumes the stored attack`,
    () => {
      let boss = actor("이누쇼키", ())
      let player = actor("Player", ~id="10000001", ())
      let {frames, current} = runHunt(
        "dt-hunt-ihnuxokiy",
        [
          Replay.raw({
            "kind": "playerSnapshot",
            "sequence": 2.0,
            "elapsedMs": 20.0,
            "playerId": player.id,
            "playerName": player.name,
            "job": 19.0,
          }),
          Replay.raw(log(3.0, 100.0, Input.action("9B63", boss, None))),
          Replay.raw(
            log(4.0, 200.0, Input.gain(firstId, boss, player, Some("00"), Some(firstSeconds))),
          ),
          Replay.raw(
            log(5.0, 240.0, Input.gain(sideId, boss, player, Some("00"), Some(sideSeconds))),
          ),
          Replay.raw(cast(6.0, 300.0, "9B94", boss.name, ())),
          Replay.raw(Driver.wire(Input.tick(7.0, 400.0))),
          Replay.raw(Driver.wire(Input.tick(8.0, 2300.0))),
          Replay.raw(Driver.wire(Input.tick(9.0, 8240.0))),
        ],
      )
      partial(
        at(frames, 6).SessionFrame.alerts,
        [
          {
            "messageKey": "marchSequence",
            "durationMs": 7800.0,
            "dueMs": 400.0,
            "values": {"first": first, "second": side},
          },
        ],
      )
      partial(
        at(frames, 7).SessionFrame.alerts,
        [
          {
            "messageKey": "smogSequence",
            "durationMs": 10500.0,
            "dueMs": 2300.0,
            "values": {"stock": "in"},
          },
        ],
      )
      partial(
        current.alerts,
        [
          {
            "messageKey": "marchSide",
            "durationMs": 4000.0,
            "dueMs": 8240.0,
            "values": {"side": side},
          },
        ],
      )
      equal(at(frames, 5).SessionFrame.sharedState, dict{})
      equal(current.sharedState, dict{})
    },
  )
)

[
  ("dt-hunt-sally", "청소부 샐리", "9636", "9639", "modelSequence"),
  ("dt-hunt-rrax", "Rrax Yity'a", "912C", "9132", "sequenceLLL"),
]->Array.forEach(((id, boss, step, finish, expected)) =>
  check(
    "field-hunts",
    id ++ " bounds an overfull sequence and accepts the next three casts",
    () => {
      let inputs = Array.fromInitializer(
        ~length=12,
        index => {
          let n = Int.toFloat(index)
          let ability = index == 7 || index == 11 ? finish : step
          Replay.raw(cast(n +. 2.0, n *. 100.0, ability, boss, ()))
        },
      )
      let {frames, current} = runHunt(id, inputs)
      equal(at(frames, 7).SessionFrame.sharedState, at(frames, 4).SessionFrame.sharedState)
      partial(at(frames, 8).SessionFrame.ruleTrace, [{"reason": "insufficientEvidence"}])
      partial(current.alerts, [{"messageKey": expected}])
    },
  )
)

check("field-hunts", "a late stock target cannot replace Ihnuxokiy's newer attack", () => {
  let boss = actor("이누쇼키", ())
  let (first, late) = Input.twoTargetRows("9B62", boss, "0012")
  let {current} = runHunt(
    "dt-hunt-ihnuxokiy",
    [
      Replay.raw(log(2.0, 100.0, first)),
      Replay.raw(log(3.0, 200.0, Input.action("9B63", boss, None))),
      Replay.raw(log(4.0, 250.0, late)),
      Replay.raw(cast(5.0, 300.0, "9B94", boss.name, ())),
      Replay.raw(Driver.wire(Input.tick(6.0, 2300.0))),
    ],
  )
  partial(current.alerts, [{"messageKey": "smogSequence", "values": {"stock": "in"}}])
})

check(
  "field-hunts",
  "Sally ignores other casters and clears incomplete models before reversing",
  () => {
    let run = start(registration("dt-hunt-sally"), "sally", "4A8", Some("en"))
    let boss = actor("Sally the Sweeper", ())
    let observe = (time, id) => run.log(time, Input.cast(id, boss, None, None))
    observe(100.0, "9636")->ignore
    observe(200.0, "9637")->ignore
    run.log(250.0, Input.cast("9638", actor("Other", ~id="40000002", ()), None, None))->ignore
    let incomplete = observe(300.0, "9639")
    equal(incomplete.alerts, [])
    partial(incomplete.ruleTrace, [{"reason": "insufficientEvidence"}])
    observe(400.0, "9637")->ignore
    observe(500.0, "9637")->ignore
    observe(600.0, "9638")->ignore
    let resolved = observe(700.0, "963b")
    partial(
      resolved.alerts,
      [
        {
          "messageKey": "modelSequence",
          "dueMs": 700.0,
          "values": {"first": "cardinals", "second": "in", "third": "in"},
        },
      ],
    )
    equal(run.failures, [])
  },
)

check(
  "field-hunts",
  "Sally consumes an overflowing sequence without reusing its last three casts",
  () => {
    let sally = registration("dt-hunt-sally")
    let run = start(sally, "sally", "4A8", Some("en"))
    let other = start(sally, "sally", "4A8", Some("en"))
    let boss = actor("Sally the Sweeper", ())
    let observe = (time, id) => run.log(time, Input.cast(id, boss, None, None))
    ["9636", "9637", "9636", "9637", "9638"]->Array.forEachWithIndex((id, index) => {
      equal(observe(100.0 +. Int.toFloat(index), id).alerts, [])
    })
    other.log(150.0, Input.cast("9636", boss, None, None))->ignore
    let overflow = observe(200.0, "9639")
    equal(overflow.alerts, [])
    partial(overflow.ruleTrace, [{"reason": "insufficientEvidence"}])
    other.log(210.0, Input.cast("9637", boss, None, None))->ignore
    other.log(220.0, Input.cast("9638", boss, None, None))->ignore
    partial(
      other.log(230.0, Input.cast("963B", boss, None, None)).alerts,
      [
        {
          "messageKey": "modelSequence",
          "values": {"first": "cardinals", "second": "in", "third": "out"},
        },
      ],
    )
    equal(other.failures, [])
    observe(300.0, "9638")->ignore
    observe(400.0, "9637")->ignore
    observe(500.0, "9637")->ignore
    partial(
      observe(600.0, "963A").alerts,
      [
        {
          "messageKey": "modelSequence",
          "dueMs": 600.0,
          "values": {"first": "cardinals", "second": "in", "third": "in"},
        },
      ],
    )
    equal(observe(700.0, "963C").alerts, [])
    equal(run.failures, [])
  },
)

check("field-hunts", "each smog deadline consumes the stock available then", () => {
  let boss = actor("이누쇼키", ())
  let {frames, current} = runHunt(
    "dt-hunt-ihnuxokiy",
    [
      Replay.raw(log(2.0, 100.0, Input.action("9B62", boss, None))),
      Replay.raw(log(3.0, 200.0, Input.cast("9B94", boss, None, None))),
      Replay.raw(log(4.0, 300.0, Input.cast("9B94", boss, None, None))),
      Replay.raw(log(5.0, 2199.0, Input.action("9B63", boss, None))),
      Replay.raw(Driver.wire(Input.tick(6.0, 2200.0))),
      Replay.raw(log(7.0, 2250.0, Input.action("9B62", boss, None))),
      Replay.raw(Driver.wire(Input.tick(8.0, 2300.0))),
    ],
  )
  partial(
    at(frames, 5).SessionFrame.alerts,
    [{"messageKey": "smogSequence", "values": {"stock": "in"}}],
  )
  partial(current.alerts, [{"messageKey": "smogSequence", "values": {"stock": "out"}}])
})

check("field-hunts", "keeps repeated Raintriller steps but spends the song once", () => {
  let {frames, current} = runHunt(
    "dt-hunt-raintriller",
    [
      Replay.raw(rainYell(2.0, 100.0, "4581", ())),
      Replay.raw(rainYell(3.0, 150.0, "4581", ())),
      Replay.raw(cast(4.0, 200.0, "9B45", "빗물흥얼이", ())),
      Replay.raw(Driver.wire(Input.tick(5.0, 700.0))),
      Replay.raw(cast(6.0, 20000.0, "9B45", "빗물흥얼이", ())),
      Replay.raw(Driver.wire(Input.tick(7.0, 20500.0))),
    ],
  )
  partial(
    at(frames, 4).SessionFrame.alerts,
    [{"messageKey": "songSequence", "values": {"first": "in", "second": "in", "third": "out"}}],
  )
  partial(current.alerts, [{"messageKey": "songUnknown"}])
})

check("field-hunts", "a stock cast alone cannot supply a second smog deadline", () => {
  let boss = actor("이누쇼키", ())
  let {frames, current} = runHunt(
    "dt-hunt-ihnuxokiy",
    [
      Replay.raw(log(2.0, 100.0, Input.action("9B62", boss, None))),
      Replay.raw(cast(3.0, 200.0, "9B94", boss.name, ())),
      Replay.raw(cast(4.0, 300.0, "9B94", boss.name, ())),
      Replay.raw(Driver.wire(Input.tick(5.0, 2200.0))),
      Replay.raw(cast(6.0, 2250.0, "9B63", boss.name, ())),
      Replay.raw(Driver.wire(Input.tick(7.0, 2300.0))),
    ],
  )
  partial(at(frames, 4).SessionFrame.alerts, [{"dueMs": 2200.0, "values": {"stock": "out"}}])
  partial(
    current.alerts,
    [
      {
        "messageKey": "smogSequence",
        "dueMs": 2300.0,
        "durationMs": 10500.0,
        "values": {"stock": "unknown"},
      },
    ],
  )
  partial(current.ruleTrace, [{"reason": "insufficientEvidence"}])
})
