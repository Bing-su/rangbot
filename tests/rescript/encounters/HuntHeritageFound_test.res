open FieldContentScenario
let log = HuntFixture.log
let urna: Input.actor = {id: "40000001", name: "가변 항아리"}
let atticus: Input.actor = {id: "40000002", name: "선구자 아티커스"}
let player: Input.actor = {id: "10000001", name: "Player One"}
[
  ("FE7", "98C5", "repel", "out", "Forced knockback => Out", "강제 넉백 => 밖으로"),
  ("FE7", "98C7", "attract", "out", "Forced draw-in => Out", "강제 끌어당김 => 밖으로"),
  ("FE8", "98C6", "attract", "in", "Forced draw-in => In", "강제 끌어당김 => 안으로"),
  ("FE8", "98C8", "repel", "in", "Forced knockback => In", "강제 넉백 => 안으로"),
]->Array.forEach(((effect, ability, magnet, move, en, ko)) =>
  checkAsync(
    "heritage-found",
    `consumes local Urna charge ${effect} on cast ${ability}`,
    async () => {
      let {current, frames, registration} = runHunt(
        "dt-hunt-urna-variabilis",
        [
          Replay.raw({
            "kind": "playerSnapshot",
            "sequence": 2.0,
            "elapsedMs": 0.0,
            "playerId": player.id,
            "job": JobIds.jobIds.pld->Int.toFloat,
          }),
          Replay.raw(log(3.0, 100.0, Input.gain(effect, urna, player, None, None))),
          Replay.raw(log(4.0, 200.0, Input.cast(ability, urna, None, None))),
          Replay.raw(
            log(
              5.0,
              300.0,
              Input.gain(effect, urna, {id: "10000002", name: "Other Player"}, None, None),
            ),
          ),
          Replay.raw(log(6.0, 400.0, Input.cast(ability, urna, None, None))),
        ],
      )
      let key = "magneticCleave"
      let values = dict{"magnet": ContentRuntime.Text(magnet), "move": ContentRuntime.Text(move)}
      partial(
        at(frames, 3).SessionFrame.alerts,
        [
          {
            "messageKey": key,
            "speechKey": key,
            "values": values,
            "durationMs": 8000.0,
            "dueMs": 200.0,
          },
        ],
      )
      partial(
        current.alerts,
        [{"messageKey": `move.${move}`, "durationMs": 8000.0, "dueMs": 400.0}],
      )
      let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
      equal(translatedMessage(i18n, key, Some({language: "en", values})), Some(en))
      equal(translatedMessage(i18n, key, Some({language: "ko", values})), Some(ko))
    },
  )
)

check("heritage-found", "Urna only remembers personal charges observed with a known player", () => {
  let gain = (seq, effect, source) =>
    Replay.raw(log(seq, seq *. 100.0, Input.gain(effect, source, player, None, None)))
  let cast = seq => Replay.raw(log(seq, seq *. 100.0, Input.cast("98C5", urna, None, None)))
  let {frames} = runHunt(
    "dt-hunt-urna-variabilis",
    [
      gain(2.0, "FE7", urna),
      Replay.raw({
        "kind": "playerSnapshot",
        "sequence": 3.0,
        "elapsedMs": 300.0,
        "playerId": player.id,
        "job": JobIds.jobIds.pld->Int.toFloat,
      }),
      cast(4.0),
      gain(5.0, "FE7", urna),
      gain(6.0, "FE8", urna),
      gain(7.0, "FE7", {...urna, name: "Other"}),
      cast(8.0),
      cast(9.0),
    ],
  )
  partial(at(frames, 3).SessionFrame.alerts, [{"messageKey": "move.out"}])
  partial(
    at(frames, 7).SessionFrame.alerts,
    [
      {
        "messageKey": "magneticCleave",
        "values": dict{
          "magnet": ContentRuntime.Text("attract"),
          "move": ContentRuntime.Text("out"),
        },
      },
    ],
  )
  partial(at(frames, 8).SessionFrame.alerts, [{"messageKey": "move.out"}])
})

let breathYell = (sequence, time, yell, ~actor=atticus.id, ()) =>
  log(sequence, time, `266 10A:${Driver.text(actor)}:3364:${yell}`)
checkAsync(
  "heritage-found",
  "uses the third Atticus yell received just after the cast and clears the route on impact",
  async () => {
    let {current, frames, registration} = runHunt(
      "dt-hunt-atticus",
      [
        Replay.raw(breathYell(2.0, 100.0, "41EA", ())),
        Replay.raw(breathYell(3.0, 200.0, "41EB", ())),
        Replay.raw(log(4.0, 300.0, Input.cast("985B", atticus, None, None))),
        Replay.raw(breathYell(5.0, 450.0, "41EC", ())),
        Replay.raw(Driver.wire(Input.tick(6.0, 499.0))),
        Replay.raw(Driver.wire(Input.tick(7.0, 500.0))),
        Replay.raw(log(8.0, 1800.0, Input.action("985B", atticus, None))),
        Replay.raw(log(9.0, 12000.0, Input.cast("985B", atticus, None, None))),
        Replay.raw(Driver.wire(Input.tick(10.0, 12200.0))),
      ],
    )
    let values = dict{
      "first": ContentRuntime.Text("front"),
      "second": ContentRuntime.Text("right"),
      "third": ContentRuntime.Text("left"),
    }
    equal(at(frames, 5).SessionFrame.alerts, [])
    partial(
      at(frames, 6).SessionFrame.alerts,
      [
        {
          "messageKey": "triple",
          "speechKey": "triple",
          "values": values,
          "dueMs": 500.0,
          "durationMs": 9800.0,
        },
      ],
    )
    equal(current.alerts, [])
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(
      translatedMessage(i18n, "triple", Some({language: "en", values})),
      Some("Start Left => Front"),
    )
    equal(
      translatedMessage(i18n, "triple", Some({language: "ko", values})),
      Some("왼쪽 시작 => 앞"),
    )
  },
)

[
  (["41F9", "41FA", "41FB"], "rotate", "Start Left => Front => Right (Keep Rotating)"),
  (
    ["41F9", "41FC", "41FD"],
    "holdSecondThenFirst",
    "Start Left => Front => Right (for 2) => Front",
  ),
  (["41FE", "4201", "4202"], "holdFirstForTwo", "Start Left => Front (for 2) => Left => Right"),
  (["41FE", "41FF", "4200"], "holdFirstThenSecond", "Start Left => Front (for 3) => Right"),
  (["4203", "4204", "4205"], "holdSecondThenThird", "Start Left => Front => Right (for 2) => Left"),
  (["4203", "4206", "4207"], "holdFirstThenThird", "Start Left => Front (for 3) => Left"),
]->Array.forEach(((yells, key, text)) =>
  checkAsync("heritage-found", `maps the Atticus second-trio order for ${key}`, async () => {
    let {current, registration} = runHunt(
      "dt-hunt-atticus",
      [
        breathYell(2.0, 100.0, "41EA", ()),
        breathYell(3.0, 200.0, "41EB", ()),
        breathYell(4.0, 300.0, "41EC", ()),
      ]
      ->Array.concat(
        yells->Array.mapWithIndex(
          (yell, index) =>
            breathYell(Int.toFloat(5 + index), Int.toFloat(400 + 100 * index), yell, ()),
        ),
      )
      ->Array.concat([log(8.0, 700.0, Input.cast("985B", atticus, None, None))])
      ->Array.map(Replay.raw)
      ->Array.concat([Replay.raw(Input.tick(9.0, 900.0))]),
    )
    partial(current.alerts, [{"messageKey": key, "dueMs": 900.0, "durationMs": 16800.0}])
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    let values = dict{
      "first": ContentRuntime.Text("front"),
      "second": ContentRuntime.Text("right"),
      "third": ContentRuntime.Text("left"),
    }
    equal(translatedMessage(i18n, key, Some({language: "en", values})), Some(text))
  })
)

check(
  "heritage-found",
  "leaves an Atticus route unknown if its yells came from a different actor",
  () => {
    let {current} = runHunt(
      "dt-hunt-atticus",
      [
        Replay.raw(breathYell(2.0, 100.0, "41EA", ~actor="40000003", ())),
        Replay.raw(breathYell(3.0, 200.0, "41EB", ~actor="40000003", ())),
        Replay.raw(breathYell(4.0, 300.0, "41EC", ~actor="40000003", ())),
        Replay.raw(log(5.0, 400.0, Input.cast("985B", atticus, None, None))),
        Replay.raw(Driver.wire(Input.tick(6.0, 600.0))),
      ],
    )
    equal(current.alerts, [])
  },
)

[
  ("41EC", "985B", "front", "right", "left"),
  ("41F1", "985C", "right", "left", "front"),
  ("41F7", "985D", "left", "right", "front"),
]->Array.forEach(((yell, castId, first, second, third)) =>
  check("heritage-found", `recovers Atticus's first trio from the cast and yell ${yell}`, () => {
    let {current} = runHunt(
      "dt-hunt-atticus",
      [
        Replay.raw(breathYell(2.0, 100.0, yell, ())),
        Replay.raw(log(3.0, 200.0, Input.cast(castId, atticus, None, None))),
        Replay.raw(Driver.wire(Input.tick(4.0, 400.0))),
      ],
    )
    partial(
      current.alerts,
      [
        {
          "messageKey": "triple",
          "values": {"first": first, "second": second, "third": third},
          "dueMs": 400.0,
          "durationMs": 9800.0,
        },
      ],
    )
  })
)

check(
  "heritage-found",
  "uses later positional yells and tolerates a duplicate without delaying the full route",
  () => {
    let {current, frames} = runHunt(
      "dt-hunt-atticus",
      [
        Replay.raw(breathYell(2.0, 100.0, "41EC", ())),
        Replay.raw(breathYell(3.0, 110.0, "41EC", ())),
        Replay.raw(log(4.0, 200.0, Input.cast("985B", atticus, None, None))),
        Replay.raw(breathYell(5.0, 350.0, "4201", ())),
        Replay.raw(Driver.wire(Input.tick(6.0, 399.0))),
        Replay.raw(Driver.wire(Input.tick(7.0, 400.0))),
      ],
    )
    equal(at(frames, 5).SessionFrame.alerts, [])
    partial(
      current.alerts,
      [
        {
          "messageKey": "holdFirstForTwo",
          "dueMs": 400.0,
          "durationMs": 16800.0,
          "values": {"first": "front", "second": "right", "third": "left"},
        },
      ],
    )
  },
)

checkAsync(
  "heritage-found",
  "keeps the shared opening route when the second trio is ambiguous",
  async () => {
    let {current, registration} = runHunt(
      "dt-hunt-atticus",
      [
        Replay.raw(breathYell(2.0, 100.0, "41EB", ())),
        Replay.raw(breathYell(3.0, 150.0, "41F9", ())),
        Replay.raw(breathYell(4.0, 160.0, "41F9", ())),
        Replay.raw(log(5.0, 200.0, Input.cast("985B", atticus, None, None))),
        Replay.raw(Driver.wire(Input.tick(6.0, 400.0))),
      ],
    )
    let values = dict{
      "first": ContentRuntime.Text("front"),
      "second": ContentRuntime.Text("right"),
      "third": ContentRuntime.Text("left"),
    }
    partial(
      current.alerts,
      [
        {
          "messageKey": "openingOnly",
          "speechKey": "openingOnly",
          "values": values,
          "dueMs": 400.0,
          "durationMs": 9800.0,
        },
      ],
    )
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(
      translatedMessage(i18n, "openingOnly", Some({language: "en", values})),
      Some("First three: Start Left => Front"),
    )
    equal(
      translatedMessage(i18n, "openingOnly", Some({language: "ko", values})),
      Some("처음 3회: 왼쪽 시작 => 앞"),
    )
  },
)

check("heritage-found", "does not guess an Atticus opening from incompatible yells", () => {
  let {current} = runHunt(
    "dt-hunt-atticus",
    [
      Replay.raw(breathYell(2.0, 100.0, "41EB", ())),
      Replay.raw(breathYell(3.0, 110.0, "41EE", ())),
      Replay.raw(log(4.0, 200.0, Input.cast("985B", atticus, None, None))),
      Replay.raw(Driver.wire(Input.tick(5.0, 400.0))),
    ],
  )
  equal(current.alerts, [])
})

check("heritage-found", "consumes Atticus yells even when the impact is missing", () => {
  let {frames, current} = runHunt(
    "dt-hunt-atticus",
    [
      Replay.raw(breathYell(2.0, 100.0, "41EB", ())),
      Replay.raw(breathYell(3.0, 150.0, "4201", ())),
      Replay.raw(log(4.0, 200.0, Input.cast("985B", atticus, None, None))),
      Replay.raw(Driver.wire(Input.tick(5.0, 400.0))),
      Replay.raw(breathYell(6.0, 450.0, "41EC", ())),
      Replay.raw(log(7.0, 20000.0, Input.cast("985B", atticus, None, None))),
      Replay.raw(Driver.wire(Input.tick(8.0, 20200.0))),
    ],
  )
  partial(at(frames, 4).SessionFrame.alerts, [{"messageKey": "holdFirstForTwo", "dueMs": 400.0}])
  equal(current.alerts, [])
})

check("heritage-found", "a repeated Atticus follow-up line does not change the route", () => {
  let {current} = runHunt(
    "dt-hunt-atticus",
    [
      Replay.raw(breathYell(2.0, 100.0, "41EB", ())),
      Replay.raw(breathYell(3.0, 150.0, "4201", ())),
      Replay.raw(log(4.0, 200.0, Input.cast("985B", atticus, None, None))),
      Replay.raw(breathYell(5.0, 300.0, "4201", ())),
      Replay.raw(Driver.wire(Input.tick(6.0, 400.0))),
    ],
  )
  partial(current.alerts, [{"messageKey": "holdFirstForTwo", "dueMs": 400.0}])
})
