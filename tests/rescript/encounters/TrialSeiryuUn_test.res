open EncounterTimelineScenario
type towerCase = {job: float, spread: string, tower: string}
type roleCase = {job: float, language: string, duty: string, text: string}
let entry = registration("dt-trial-seiryu-un")
let registration = entry
let boss: Input.actor = {id: "40000001", name: "Seiryu"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let driver = (~job=JobIds.jobIds.pld->Int.toFloat, ~language="en", ()) => {
  let run = createDriver(registration, "seiryu", Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "516")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": job,
    }),
  )->ignore
  run
}
let marker = target => {
  Driver.text("TargetIcon 1B:" ++ target) ++ ":Target:0000:0000:00A9:0000:0000:0000"
}
check(
  "seiryu-un",
  "cancels the add enrage and reanchors the following row on the intermission action",
  () => {
    let run = driver()
    run.log(50.0, "260 104:0:0:1:0")->ignore
    run.log(100.0, "260 104:0:1:0:1")->ignore
    equal(
      timelineFrame(run.tick(105000.0))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("fight/opening"),
    )
    let transitioned = run.log(120000.0, Input.action("ABC0", boss, None))
    equal(
      timelineFrame(transitioned)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("fight/main"),
    )
    equal(remaining(run, "/dragon-s-wake-4270"), Some(27000.0))
    equal(
      timelineFrame(run.tick(250000.0))
      ->Option.map(frame => frame.TimelineState.cues)
      ->Option.map(values =>
        values->Array.some(({eventId}) => eventId->String.endsWith("/enrage-1600"))
      ),
      Some(false),
    )
  },
)

check("seiryu-un", "keeps one line stack reminder and the separate healer group reminder", () => {
  let run = driver()
  run.log(1000.0, Input.action("ABC0", boss, None))->ignore
  equal(run.tick(94299.0).alerts, [])
  partial(
    run.tick(94300.0).alerts,
    [
      {
        "messageKey": "global.stackMarker",
        "speechKey": "global.stackMarker",
        "severity": "info",
        "dueMs": 94300.0,
      },
    ],
  )
  equal(run.tick(96300.0).alerts, [])
  partial(
    run.tick(186800.0).alerts,
    [{"messageKey": "global.healerGroups", "speechKey": "global.healerGroups", "dueMs": 186800.0}],
  )
})

(
  [
    {
      job: JobIds.jobIds.pld->Int.toFloat,
      language: "en",
      duty: "take",
      text: "Grab Tank Tether, Point Cleave Away",
    },
    {
      job: JobIds.jobIds.blu->Int.toFloat,
      language: "ko",
      duty: "take",
      text: "탱커 선 가져오기, 탱버 밖으로 향하게 하기",
    },
    {
      job: JobIds.jobIds.whm->Int.toFloat,
      language: "en",
      duty: "avoid",
      text: "Avoid Tank Cleaves",
    },
  ]: array<roleCase>
)->Array.forEach(({job, language, duty, text}) =>
  checkAsync(
    "seiryu-un",
    `preserves Kanabo role guidance at seven seconds before impact (${Driver.text(job)})`,
    async () => {
      let run = driver(~job, ~language, ())
      run.log(1000.0, Input.action("ABC0", boss, None))->ignore
      equal(
        run.tick(261499.0).alerts->Array.some(({messageKey}) => messageKey == "kanaboTether"),
        false,
      )
      let frame = run.tick(261500.0)
      partial(
        frame.alerts,
        [
          {
            "messageKey": "kanaboTether",
            "speechKey": "kanaboTether",
            "dueMs": 261500.0,
            "values": {"duty": duty},
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(
        translatedMessage(
          i18n,
          "kanaboTether",
          Some({values: dict{"duty": ContentRuntime.Text(duty)}}),
        ),
        Some(text),
      )
    },
  )
)

(
  [
    {job: JobIds.jobIds.pld->Int.toFloat, spread: "spreadDpsTowers", tower: "getSupportTower"},
    {job: JobIds.jobIds.drg->Int.toFloat, spread: "spreadSupportTowers", tower: "getDpsTower"},
  ]: array<towerCase>
)->Array.forEach(({job, spread, tower}) =>
  check(
    "seiryu-un",
    `counts distinct Serpent Ascending marks after Aramitama recovery (${Driver.text(job)})`,
    () => {
      let run = driver(~job, ())
      equal(run.log(100.0, marker(player.id)).alerts, [])
      run.log(200.0, Input.action("ABDB", boss, None))->ignore
      run.log(300.0, Input.cast("AC02", boss, None, None))->ignore
      run.log(400.0, marker(other.id))->ignore
      run.log(500.0, marker("10000003"))->ignore
      run.log(600.0, marker("10000004"))->ignore
      equal(run.log(650.0, marker(other.id)).alerts, [])
      partial(
        run.log(700.0, marker("10000005")).alerts,
        [{"messageKey": tower, "severity": "alarm", "dueMs": 700.0}],
      )
      partial(run.tick(1300.0).alerts, [{"messageKey": "global.baitPuddles", "dueMs": 1300.0}])
      run.log(2000.0, Input.cast("AC02", boss, None, None))->ignore
      partial(
        run.log(2100.0, marker(player.id)).alerts,
        [{"messageKey": spread, "severity": "info", "dueMs": 2100.0}],
      )
    },
  )
)

check(
  "seiryu-un",
  "uses the extra cast heading for snake movement and clears the progression on wipe",
  () => {
    let run = driver()
    partial(
      run.log(100.0, "263 107:40000002:ABEE:100:100:0:1.5707963267948966").alerts,
      [{"messageKey": "goTowardSnakes", "values": {"dir": "W"}, "severity": "alarm"}],
    )
    partial(
      run.log(200.0, "263 107:40000002:ABEE:100:100:0:-1.5707963267948966").alerts,
      [{"messageKey": "knockbackTowardSnakes", "values": {"dir": "E"}, "severity": "alarm"}],
    )
    run.log(300.0, wipe)->ignore
    partial(
      run.log(400.0, "263 107:40000002:ABEE:100:100:0:0").alerts,
      [{"messageKey": "goTowardUnknownSnakes"}],
    )
  },
)

[("ABFC", "inThenOut", "global.getOut"), ("ABFA", "outThenIn", "global.getIn")]->Array.forEach(((
  id,
  first,
  second,
)) =>
  check("seiryu-un", `keeps Onmyo Sigil ${id}'s two orders and their onset`, () => {
    let run = driver()
    partial(
      run.log(100.0, Input.cast(id, boss, None, None)).alerts,
      [{"messageKey": first, "dueMs": 100.0}],
    )
    equal(run.tick(2799.0).alerts, [])
    partial(run.tick(2800.0).alerts, [{"messageKey": second, "dueMs": 2800.0}])
  })
)

check("seiryu-un", "applies Cursekeeper targeting and the non-tank follow-up independently", () => {
  let tank = driver()
  partial(
    tank.log(100.0, Input.cast("ABC9", boss, Some(player), None)).alerts,
    [{"messageKey": "tankSwap"}],
  )
  partial(
    tank.log(200.0, Input.cast("ABC9", boss, Some(other), None)).alerts,
    [{"messageKey": "swapThenBuster"}],
  )
  equal(tank.tick(3200.0).alerts, [])
  let healer = driver(~job=JobIds.jobIds.whm->Int.toFloat, ())
  equal(healer.log(100.0, Input.cast("ABC9", boss, Some(other), None)).alerts, [])
  partial(healer.tick(3100.0).alerts, [{"messageKey": "awayFromTanks", "dueMs": 3100.0}])
})

check("seiryu-un", "only player marks count toward the four Serpent Ascending assignments", () => {
  let run = driver()
  run.log(200.0, Input.action("ABDB", boss, None))->ignore
  run.log(300.0, Input.cast("AC02", boss, None, None))->ignore
  [other.id, "10000003", "10000004", boss.id]->Array.forEach(id =>
    equal(run.log(400.0, marker(id)).alerts, [])
  )
  partial(run.log(500.0, marker("10000005")).alerts, [{"messageKey": "getSupportTower"}])
  equal(run.log(600.0, marker(player.id)).alerts, [])
})

check(
  "seiryu-un",
  "keeps the personal swap without a contradictory warning when job is unknown",
  () => {
    let run = driver(~job=0.0, ())
    partial(
      run.log(100.0, Input.cast("ABC9", boss, Some(player), None)).alerts,
      [{"messageKey": "tankSwap"}],
    )
    equal(run.tick(3100.0).alerts, [])
  },
)
