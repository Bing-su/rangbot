open FieldContentScenario
let log = HuntFixture.log
let boss: Input.actor = {id: "40000001", name: "Heshuala"}
let gain = (sequence, time, effect, ~target=boss, ()) =>
  log(sequence, time, Input.gain(effect, boss, target, None, None))
let release = (sequence, time, ~target=boss, ()) =>
  log(
    sequence,
    time,
    `StatusRemove 1E:F8B:Charge:0.00:40000001:Heshuala:${Driver.text(target.id)}:${Driver.text(
        target.name,
      )}:00:50000:50000`,
  )
[
  (
    "F89",
    "laterIntercards",
    "intercards",
    "(intercards later)",
    "(나중에 대각선)",
    "Intercards",
    "대각선",
  ),
  (
    "F8A",
    "laterCardinals",
    "cardinals",
    "(cardinals later)",
    "(나중에 십자방향)",
    "Cardinals",
    "십자방향",
  ),
]->Array.forEach(((effect, early, now, earlyEn, earlyKo, nowEn, nowKo)) =>
  checkAsync(
    "heshuala",
    `retains and consumes ${effect} with bilingual display and speech`,
    async () => {
      let {registration} = runHunt("dt-hunt-heshuala", [])
      let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
      equal(translatedMessage(i18n, early, Some({language: "en"})), Some(earlyEn))
      equal(translatedMessage(i18n, early, Some({language: "ko"})), Some(earlyKo))
      equal(translatedMessage(i18n, now, Some({language: "en"})), Some(nowEn))
      equal(translatedMessage(i18n, now, Some({language: "ko"})), Some(nowKo))
      ["Heshuala", "헤쉬왈라"]->Array.forEach(
        name => {
          let target: Input.actor = {...boss, name}
          let {frames, current} = runHunt(
            "dt-hunt-heshuala",
            [
              Replay.raw(gain(2.0, 100.0, effect, ~target, ())),
              Replay.raw(release(3.0, 200.0, ~target, ())),
              Replay.raw(release(4.0, 300.0, ~target, ())),
            ],
          )
          partial(
            at(frames, 1).SessionFrame.alerts,
            [
              {
                "messageKey": early,
                "speechKey": early,
                "severity": "info",
                "dueMs": 100.0,
                "durationMs": 3000.0,
              },
            ],
          )
          partial(
            at(frames, 2).SessionFrame.alerts,
            [
              {
                "messageKey": now,
                "speechKey": now,
                "severity": "alert",
                "dueMs": 200.0,
                "durationMs": 3000.0,
              },
            ],
          )
          equal(current.alerts, [])
          partial(current.ruleTrace, [{"reason": "insufficientEvidence"}])
        },
      )
    },
  )
)

check("heshuala", "keeps only the latest stored shape across successive releases", () => {
  let {frames, current} = runHunt(
    "dt-hunt-heshuala",
    [
      Replay.raw(gain(2.0, 100.0, "F89", ())),
      Replay.raw(gain(3.0, 200.0, "F8A", ())),
      Replay.raw(release(4.0, 300.0, ())),
      Replay.raw(gain(5.0, 400.0, "F89", ())),
      Replay.raw(release(6.0, 500.0, ())),
    ],
  )
  equal(
    frames->Array.flatMap(frame => frame.alerts)->Array.map(alert => alert.messageKey),
    ["laterIntercards", "laterCardinals", "cardinals", "laterIntercards", "intercards"],
  )
  equal(current.sharedState, dict{})
})

["Heshuala", "헤쉬왈라"]->Array.forEach(name =>
  check("heshuala", `announces Electrical Overload from ${name} immediately`, () => {
    let {current} = runHunt(
      "dt-hunt-heshuala",
      [Replay.raw(log(2.0, 100.0, Input.cast("98C1", {...boss, name}, None, None)))],
    )
    partial(
      current.alerts,
      [
        {
          "messageKey": "global.aoe",
          "speechKey": "global.aoe",
          "severity": "info",
          "dueMs": 100.0,
          "durationMs": 3000.0,
        },
      ],
    )
  })
)

check(
  "heshuala",
  "does not infer a shape on a cold release or reuse it for a replacement boss",
  () => {
    let {frames, current} = runHunt(
      "dt-hunt-heshuala",
      [
        Replay.raw(release(2.0, 100.0, ())),
        Replay.raw(gain(3.0, 200.0, "F89", ())),
        Replay.raw(log(4.0, 300.0, Input.cast("98C1", {...boss, id: "40000002"}, None, None))),
        Replay.raw(release(5.0, 400.0, ~target={...boss, id: "40000002"}, ())),
      ],
    )
    equal(at(frames, 1).SessionFrame.alerts, [])
    equal(current.alerts, [])
    partial(current.ruleTrace, [{"reason": "insufficientEvidence"}])
  },
)

check("heshuala", "ignores another actor's effects and casts", () => {
  let other: Input.actor = {id: "40000002", name: "Other"}
  let {frames, current} = runHunt(
    "dt-hunt-heshuala",
    [
      Replay.raw(gain(2.0, 100.0, "F89", ~target=other, ())),
      Replay.raw(release(3.0, 200.0, ~target=other, ())),
      Replay.raw(log(4.0, 300.0, Input.cast("98C1", other, None, None))),
      Replay.raw(release(5.0, 400.0, ())),
    ],
  )
  equal(frames->Array.flatMap(frame => frame.alerts), [])
  partial(current.ruleTrace, [{"reason": "insufficientEvidence"}])
})

check("heshuala", "only losing Charge on the boss spends the previewed shape", () => {
  let other: Input.actor = {id: "40000002", name: "Other"}
  let {frames, current} = runHunt(
    "dt-hunt-heshuala",
    [
      Replay.raw(gain(2.0, 100.0, "F89", ())),
      Replay.raw(gain(3.0, 200.0, "F8B", ())),
      Replay.raw(gain(4.0, 300.0, "F8A", ~target=other, ())),
      Replay.raw(release(5.0, 400.0, ~target=other, ())),
      Replay.raw(release(6.0, 500.0, ())),
      Replay.raw(release(7.0, 600.0, ())),
    ],
  )
  equal(
    frames->Array.flatMap(frame => frame.alerts)->Array.map(alert => alert.messageKey),
    ["laterIntercards", "intercards"],
  )
  partial(at(frames, 5).SessionFrame.alerts, [{"dueMs": 500.0}])
  partial(current.ruleTrace, [{"reason": "insufficientEvidence"}])
})

check(
  "heshuala",
  "defeating the original boss keeps its late release from displacing the replacement",
  () => {
    let next: Input.actor = {...boss, id: "40000002"}
    let {frames, current} = runHunt(
      "dt-hunt-heshuala",
      [
        Replay.raw(gain(2.0, 100.0, "F89", ())),
        Replay.raw(log(3.0, 150.0, "Death 19:40000001:Heshuala:10000001:Player")),
        Replay.raw(gain(4.0, 200.0, "F8A", ~target=next, ())),
        Replay.raw(release(5.0, 300.0, ())),
        Replay.raw(release(6.0, 400.0, ~target=next, ())),
      ],
    )
    partial(at(frames, 3).SessionFrame.alerts, [{"messageKey": "laterCardinals"}])
    let late = at(frames, 4)
    equal(late.rootActorId, Some("40000002"))
    equal(late.alerts, [])
    partial(current.alerts, [{"messageKey": "cardinals"}])
    equal(current.contentFailures, [])
  },
)
