open EncounterScenario

let registration = registration("dt-dungeon-yuweyawata")
let enter = language => start(registration, "yuweyawata", "4DA", language)
let verify = (title, run) => check("yuweyawata", title, run)
let verifyAsync = (title, run) => checkAsync("yuweyawata", title, run)

let spawn = (actor, npcNameId, npcBaseId) =>
  `AddCombatant 03:${actor}:번개 돌:00:64:0000:00::${npcNameId}:${npcBaseId}:1:1:0:0:0:0:0:0:0:0`
[
  (
    "en",
    "Lunipyati",
    "9E9E",
    38700.0,
    "leaping-earth-first",
    "leaping-earth-arcs-31015",
    1500.0,
    61900.0,
  ),
  (
    "ko",
    "루니퍄티",
    "9E9F",
    33700.0,
    "boulder-dance-first",
    "boulder-dance-33060",
    6000.0,
    66900.0,
  ),
]->Array.forEach(((language, name, skill, at, route, firstRow, remainingMs, joinAfter)) =>
  verify(
    `starts the ${language} route selected by ${name} using ${skill} and joins at Crater Carve`,
    () => {
      let run = enter(Some(language))
      let opening = run.log(1000.0, "SystemLogMessage 29:80000001:7DC:0:140A:F")
      let frame = timelineFrame(opening)->Option.getOrThrow(~message="Missing Lunipyati timeline")

      equal(
        TimelineRuntime.project(
          frame,
          {horizonMs: 50000.0, maxRows: 25.0},
        ).alternatives->Array.length,
        2,
      )
      let boss: Input.actor = {id: "40000001", name}
      let selected = run.log(at, Input.cast(skill, boss, None, None))
      equal(observedPhase(selected), Some("lunipyati/opening/order/" ++ route))
      equal(remaining(run, "/" ++ firstRow), Some(remainingMs))
      let carve = Input.cast("9E9C", boss, None, None)
      let tooEarly = run.log(at +. joinAfter -. 10001.0, carve)
      equal(observedPhase(tooEarly), observedPhase(selected))
      equal(remaining(run, "/crater-carve-35070"), Some(17001.0))
      let joined = run.log(at +. joinAfter, carve)
      equal(observedPhase(joined), Some("lunipyati/crater-carve"))
      equal(remaining(run, "/crater-carve-35070"), Some(7000.0))
    },
  )
)

[("9E9E", 37700.0, 61900.0), ("9E9F", 32700.0, 66900.0)]->Array.forEach(((skill, at, duration)) =>
  verify(`joins after ${skill} on schedule and corrects when Crater Carve arrives late`, () => {
    let run = enter(None)
    run.log(1000.0, "SystemLogMessage 29:80000001:7DC:0:140A:F")->ignore
    let boss: Input.actor = {id: "40000001", name: "Lunipyati"}
    run.log(1000.0 +. at, Input.cast(skill, boss, None, None))->ignore
    let joinAt = 1000.0 +. at +. duration
    equal(observedPhase(run.tick(joinAt)), Some("lunipyati/crater-carve"))
    equal(remaining(run, "/crater-carve-35070"), Some(7000.0))
    run.log(joinAt +. 1000.0, Input.cast("9E9C", boss, None, None))->ignore
    equal(remaining(run, "/crater-carve-35070"), Some(7000.0))
  })
)

[false, true]->Array.forEach(sealed =>
  verify(
    `recovers on Crater Carve without an observed route, seal seen ${Bool.toString(sealed)}`,
    () => {
      let run = enter(None)
      if sealed {
        run.log(16000.0, "SystemLogMessage 29:80000001:7DD:0:140A:0")->ignore
      }
      let boss: Input.actor = {id: "40000001", name: "Lunipyati"}
      let joined = run.log(101000.0, Input.cast("9E9C", boss, None, None))
      equal(observedPhase(joined), Some("lunipyati/crater-carve"))
      run.log(124000.0, Input.action("9EA2", boss, None))->ignore
      equal(remaining(run, "/rock-blast-35267"), Some(1600.0))
      run.log(130000.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
      equal(run.upcoming(), [])
    },
  )
)

[
  ("en", "Lindblum Zaghnal", "Away from falling pillar"),
  ("ko", "린드블룸 자그날", "기둥 추락지점에서 멀리 떨어지기"),
]->Array.forEach(((language, boss, expected)) =>
  verifyAsync(`warns five seconds before the pillar lands with ${language} logs`, async () => {
    let run = enter(Some(language))
    let cast = `StartsCasting 14:40000001:${boss}:9EB0:Caber Toss:E0000000::8.00:0:0:0:0`
    run.log(1000.0, cast)->ignore
    equal(run.tick(3999.0).alerts, [])
    partial(
      run.tick(4000.0).alerts,
      [
        {
          "messageKey": "awayFromPillar",
          "dueMs": 4000.0,
          "durationMs": 5000.0,
          "severity": "info",
        },
      ],
    )
    let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
    equal(translated(i18n, "awayFromPillar", None), Some(expected))
  })
)

["2.50", "5.00"]->Array.forEach(seconds =>
  verify(`warns immediately when Caber Toss lasts ${seconds} seconds`, () => {
    let run = enter(Some("en"))
    let cast = `StartsCasting 14:40000001:Lindblum Zaghnal:9EB0:Caber Toss:E0000000::${seconds}:0:0:0:0`
    partial(run.log(1000.0, cast).alerts, [{"messageKey": "awayFromPillar", "dueMs": 1000.0}])
  })
)

verify("calls for Raw Electrope from npcNameId across localized names", () => {
  let run = enter(Some("ko"))
  equal(run.log(1000.0, spawn("40000001", "1", "13622")).alerts, [])
  partial(run.log(2000.0, spawn("40000002", "13622", "1")).alerts, [{"messageKey": "killAdds"}])
  equal(run.log(2999.0, spawn("40000003", "13622", "1")).alerts, [])
})

verify("shares the Lost Hope suppression window across both action effect line types", () => {
  let run = enter(None)
  let hit = Input.action("9EC5", {id: "40000001", name: "Overseer Kanilokka"}, None)
  partial(
    run.log(1000.0, hit->String.replaceRegExp(/^21\|/, "22|")).alerts,
    [{"messageKey": "global.getOut", "dueMs": 1000.0, "durationMs": 17000.0}],
  )
  equal(run.log(1100.0, hit).alerts, [])
})

verify("a fresh arena opening cancels outstanding work from the previous pull", () => {
  let run = enter(None)
  run.log(
    1000.0,
    "StartsCasting 14:40000001:Lindblum Zaghnal:9EB0:Caber Toss:E0000000::8.00:0:0:0:0",
  )->ignore
  run.log(1500.0, "SystemLogMessage 29:80000001:7DC:0:1408:F")->ignore
  equal(run.tick(4000.0).alerts, [])
})
