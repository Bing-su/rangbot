open FieldContentScenario
let log = HuntFixture.log
let cast = (sequence, elapsedMs, ability, ~id="40000001", ~name="Rrax Yity'a", ()) =>
  log(sequence, elapsedMs, Input.cast(ability, {id, name}, None, None))
checkAsync(
  "rrax",
  "retains Rrax's observed directions and translates its sequence in either content language",
  async () => {
    let {current, registration} = runHunt(
      "dt-hunt-rrax",
      [
        Replay.raw(cast(2.0, 100.0, "912C", ())),
        Replay.raw(cast(3.0, 200.0, "912D", ())),
        Replay.raw(cast(4.0, 300.0, "912E", ())),
        Replay.raw(cast(5.0, 400.0, "9132", ())),
      ],
    )
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    partial(
      current.alerts,
      [
        {
          "dueMs": 400.0,
          "messageKey": "sequenceLRL",
          "speechKey": "sequenceLRL",
          "severity": "alert",
          "durationMs": 11500.0,
        },
      ],
    )
    equal(current.sharedState, {"safe": []})
    equal(
      translatedMessage(i18n, "sequenceLRL", Some({language: "en"})),
      Some("Left → Right → Left"),
    )
    equal(
      translatedMessage(i18n, "sequenceLRL", Some({language: "ko"})),
      Some("왼쪽 → 오른쪽 → 왼쪽"),
    )
    equal(current.world.combat, None)
  },
)

[
  ("91FC", "awayFromFront", "Away From Front", "대상 전방 피하기"),
  ("912C", "left", "Left", "왼쪽"),
  ("912E", "left", "Left", "왼쪽"),
  ("912D", "right", "Right", "오른쪽"),
  ("912F", "right", "Right", "오른쪽"),
]->Array.forEach(((ability, key, en, ko)) =>
  checkAsync("rrax", `preserves ${ability} immediate display and speech`, async () => {
    let {registration} = runHunt("dt-hunt-rrax", [])
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(translatedMessage(i18n, key, Some({language: "en"})), Some(en))
    equal(translatedMessage(i18n, key, Some({language: "ko"})), Some(ko))
    ["Rrax Yity'a", "라슈이챠"]->Array.forEach(
      name => {
        let {current} = runHunt(
          "dt-hunt-rrax",
          [Replay.raw(cast(2.0, 100.0, ability, ~id="40000001", ~name, ()))],
        )
        partial(
          current.alerts,
          [
            {
              "dueMs": 100.0,
              "messageKey": key,
              "speechKey": key,
              "durationMs": 3000.0,
              "severity": "alert",
            },
          ],
        )
      },
    )
    equal(
      runHunt(
        "dt-hunt-rrax",
        [Replay.raw(cast(2.0, 100.0, ability, ~id="40000001", ~name="Other", ()))],
      ).current.alerts,
      [],
    )
  })
)

check("rrax", "starts fresh after a complete triple even when adjacent directions repeat", () => {
  let {frames, current} = runHunt(
    "dt-hunt-rrax",
    [
      Replay.raw(cast(2.0, 100.0, "912C", ())),
      Replay.raw(cast(3.0, 200.0, "912E", ())),
      Replay.raw(cast(4.0, 300.0, "912D", ())),
      Replay.raw(cast(5.0, 400.0, "9132", ())),
      Replay.raw(cast(6.0, 500.0, "912F", ())),
      Replay.raw(cast(7.0, 600.0, "912C", ())),
      Replay.raw(cast(8.0, 700.0, "912E", ())),
      Replay.raw(cast(9.0, 800.0, "9132", ())),
    ],
  )
  partial(at(frames, 4).SessionFrame.alerts, [{"messageKey": "sequenceLLR"}])
  partial(current.alerts, [{"messageKey": "sequenceRLL"}])
})

check("rrax", "consumes the sequence and collects the next one independently", () => {
  let {frames, current} = runHunt(
    "dt-hunt-rrax",
    [
      Replay.raw(cast(2.0, 100.0, "912C", ())),
      Replay.raw(cast(3.0, 200.0, "912D", ())),
      Replay.raw(cast(4.0, 300.0, "912E", ())),
      Replay.raw(cast(5.0, 400.0, "9132", ())),
      Replay.raw(cast(6.0, 500.0, "9132", ())),
      Replay.raw(cast(7.0, 600.0, "912F", ())),
      Replay.raw(cast(8.0, 700.0, "912E", ())),
      Replay.raw(cast(9.0, 800.0, "912D", ())),
      Replay.raw(cast(10.0, 900.0, "9132", ())),
    ],
  )
  partial(at(frames, 5).SessionFrame.alerts, [{"messageKey": "unknown"}])
  partial(
    current.alerts,
    [{"messageKey": "sequenceRLR", "speechKey": "sequenceRLR", "dueMs": 900.0}],
  )
  equal(current.sharedState, {"safe": []})
})

check("rrax", "does not combine observations from different bosses", () => {
  let {current} = runHunt(
    "dt-hunt-rrax",
    [
      Replay.raw(cast(2.0, 100.0, "912C", ())),
      Replay.raw(cast(3.0, 200.0, "912D", ())),
      Replay.raw(cast(4.0, 300.0, "912E", ~id="40000002", ())),
      Replay.raw(cast(5.0, 400.0, "9132", ~id="40000002", ())),
    ],
  )
  partial(current.alerts, [{"messageKey": "unknown", "speechKey": "unknown"}])
  partial(current.ruleTrace, [{"reason": "insufficientEvidence"}])
})

[[], ["912C"], ["912C", "912D"], ["912C", "912D", "912E", "912F"]]->Array.forEach(abilities =>
  check("rrax", `rejects incomplete or excessive observations (${Driver.text(abilities)})`, () => {
    let inputs =
      abilities->Array.mapWithIndex(
        (ability, index) =>
          Replay.raw(cast(Int.toFloat(index + 2), Int.toFloat(index * 100), ability, ())),
      )
    let {current} = runHunt(
      "dt-hunt-rrax",
      inputs->Array.concat([
        Replay.raw(cast(Int.toFloat(abilities->Array.length + 2), 500.0, "9132", ())),
      ]),
    )
    partial(
      current.alerts,
      [{"messageKey": "unknown", "speechKey": "unknown", "durationMs": 11500.0}],
    )
    partial(current.ruleTrace, [{"reason": "insufficientEvidence"}])
    equal(current.sharedState, {"safe": []})
  })
)

check("rrax", "starts a new sequence on same-territory entry even with a reused actor ID", () => {
  let {frames, current} = runHunt(
    "dt-hunt-rrax",
    [
      Replay.raw(cast(2.0, 100.0, "912C", ())),
      Replay.raw(cast(3.0, 200.0, "912D", ())),
      Replay.raw(log(4.0, 300.0, "Territory 01:4A5:New instance")),
      Replay.raw(cast(5.0, 400.0, "912E", ())),
      Replay.raw(cast(6.0, 500.0, "9132", ())),
      Replay.raw(cast(7.0, 600.0, "912D", ())),
      Replay.raw(cast(8.0, 700.0, "912E", ())),
      Replay.raw(cast(9.0, 800.0, "912F", ())),
      Replay.raw(cast(10.0, 900.0, "9132", ())),
    ],
  )
  partial(at(frames, 5).SessionFrame.alerts, [{"messageKey": "unknown"}])
  partial(current.alerts, [{"messageKey": "sequenceRLR"}])
})
