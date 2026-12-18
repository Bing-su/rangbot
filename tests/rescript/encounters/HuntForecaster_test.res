open FieldContentScenario
let log = HuntFixture.log
let cast = (sequence, time, ability, ~id="4000A001", ~name="The Forecaster", ()) =>
  log(sequence, time, Input.cast(ability, {id, name}, None, None))
let yell = (sequence, time, yellId, ~id="4000A001", ()) =>
  log(sequence, time, `266 10A:${Driver.text(id)}:347D:${yellId}`)
checkAsync(
  "forecaster",
  "combines Forecaster yells, repeated climate revisions and casts from the same actor",
  async () => {
    let {current, registration} = runHunt(
      "dt-hunt-forecaster",
      [
        Replay.raw(log(2.0, 100.0, "266 10A:4000a001:347d:425e")),
        Replay.raw(log(3.0, 200.0, "266 10A:4000a001:347d:428a")),
        Replay.raw(log(4.0, 300.0, "266 10A:4000a001:347d:428c")),
        Replay.raw(cast(5.0, 400.0, "967C", ~id="4000a001", ())),
      ],
    )
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    partial(
      current.alerts,
      [
        {
          "messageKey": "sequence",
          "speechKey": "sequence",
          "severity": "alert",
          "dueMs": 400.0,
          "durationMs": 11000.0,
          "values": {"first": "out", "second": "out", "third": "out"},
        },
      ],
    )
    equal(current.contentFailures, [])
    equal(
      translatedMessage(
        i18n,
        "sequence",
        Some({language: "ko", values: ?alertValues(current.alerts->Array.get(0))}),
      ),
      Some("밖으로 → 밖으로 → 밖으로"),
    )
  },
)

[
  ("9684", "global.getUnder", "Get Under", "대상 아래로"),
  ("9685", "outOfMelee", "Out of Melee", "근접범위 밖으로"),
  ("9686", "global.getBehind", "Get Behind", "뒤로 이동"),
  ("9687", "global.intercards", "Intercards", "대각선"),
]->Array.forEach(((ability, key, en, ko)) =>
  checkAsync(
    "forecaster",
    `preserves ${ability} immediate bilingual display and speech`,
    async () => {
      let {registration} = runHunt("dt-hunt-forecaster", [])
      let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
      equal(translatedMessage(i18n, key, Some({language: "en"})), Some(en))
      equal(translatedMessage(i18n, key, Some({language: "ko"})), Some(ko))
      ["The Forecaster", "기상예보기"]->Array.forEach(
        name => {
          partial(
            runHunt(
              "dt-hunt-forecaster",
              [Replay.raw(cast(2.0, 100.0, ability, ~id="4000A001", ~name, ()))],
            ).current.alerts,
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
        },
      )
      equal(
        runHunt(
          "dt-hunt-forecaster",
          [Replay.raw(cast(2.0, 100.0, ability, ~id="4000A001", ~name="Other", ()))],
        ).current.alerts,
        [],
      )
    },
  )
)

[
  (
    "425E",
    "967C",
    "Get Under → Out → Intercards",
    "대상 아래로 → 밖으로 → 대각선",
  ),
  (
    "425F",
    "967E",
    "Out → Get Behind → Get Under",
    "밖으로 → 뒤로 이동 → 대상 아래로",
  ),
  (
    "4260",
    "9680",
    "Intercards → Out → Get Behind",
    "대각선 → 밖으로 → 뒤로 이동",
  ),
  (
    "4261",
    "9682",
    "Get Behind → Get Under → Out",
    "뒤로 이동 → 대상 아래로 → 밖으로",
  ),
]->Array.forEach(((forecast, ability, en, ko)) =>
  checkAsync("forecaster", `renders and consumes forecast ${forecast}`, async () => {
    let {frames, current, registration} = runHunt(
      "dt-hunt-forecaster",
      [
        Replay.raw(yell(2.0, 100.0, forecast, ())),
        Replay.raw(cast(3.0, 200.0, ability, ())),
        Replay.raw(cast(4.0, 300.0, ability, ())),
      ],
    )
    let alert = at(frames, 2).SessionFrame.alerts->Array.get(0)
    partial(
      alert->Option.getOrThrow,
      {"messageKey": "sequence", "speechKey": "sequence", "dueMs": 200.0, "durationMs": 11000.0},
    )
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(
      translatedMessage(i18n, "sequence", Some({language: "en", values: ?alertValues(alert)})),
      Some(en),
    )
    equal(
      translatedMessage(i18n, "sequence", Some({language: "ko", values: ?alertValues(alert)})),
      Some(ko),
    )
    equal(current.alerts, [])
    equal(current.sharedState, {"safe": []})
  })
)

[
  ("425E", "428A", "under", "out", "under"),
  ("425F", "428B", "out", "intercards", "under"),
  ("4261", "428C", "behind", "out", "out"),
  ("4260", "428D", "intercards", "behind", "behind"),
]->Array.forEach(((forecast, change, first, second, third)) =>
  check("forecaster", `applies climate revision ${forecast}/${change} before the cast`, () => {
    let {current} = runHunt(
      "dt-hunt-forecaster",
      [
        Replay.raw(yell(2.0, 100.0, forecast, ())),
        Replay.raw(yell(3.0, 200.0, change, ())),
        Replay.raw(cast(4.0, 300.0, "967C", ())),
      ],
    )
    partial(
      current.alerts,
      [
        {
          "messageKey": "sequence",
          "values": {"first": first, "second": second, "third": third},
          "dueMs": 300.0,
        },
      ],
    )
  })
)

check("forecaster", "does not infer the forecast from a revision or a replacement actor", () => {
  let {frames, current} = runHunt(
    "dt-hunt-forecaster",
    [
      Replay.raw(yell(2.0, 100.0, "428A", ())),
      Replay.raw(cast(3.0, 200.0, "967C", ())),
      Replay.raw(yell(4.0, 300.0, "425E", ())),
      Replay.raw(cast(5.0, 400.0, "967C", ~id="4000A002", ())),
    ],
  )
  equal(at(frames, 2).SessionFrame.alerts, [])
  equal(current.alerts, [])
  partial(current.ruleTrace, [{"reason": "insufficientEvidence"}])
})

check("forecaster", "replaces an older forecast and starts fresh after a completed channel", () => {
  let {frames, current} = runHunt(
    "dt-hunt-forecaster",
    [
      Replay.raw(yell(2.0, 100.0, "425E", ())),
      Replay.raw(yell(3.0, 200.0, "428A", ())),
      Replay.raw(yell(4.0, 300.0, "425F", ())),
      Replay.raw(cast(5.0, 400.0, "967C", ())),
      Replay.raw(yell(6.0, 500.0, "4260", ())),
      Replay.raw(cast(7.0, 600.0, "9682", ())),
    ],
  )
  partial(
    at(frames, 4).SessionFrame.alerts,
    [{"values": {"first": "out", "second": "behind", "third": "under"}}],
  )
  partial(current.alerts, [{"values": {"first": "intercards", "second": "out", "third": "behind"}}])
  equal(current.sharedState, {"safe": []})
})

check(
  "forecaster",
  "does not announce a Forecaster sequence when its earlier yell was not observed",
  () => {
    let {current} = runHunt("dt-hunt-forecaster", [Replay.raw(cast(2.0, 100.0, "967C", ()))])
    equal(current.alerts, [])
    partial(current.ruleTrace, [{"reason": "insufficientEvidence"}])
  },
)
