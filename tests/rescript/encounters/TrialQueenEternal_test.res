open EncounterTimelineScenario
let registration = registration("dt-trial-queen-eternal")
let entry = registration
let boss: Input.actor = {id: "40000001", name: "Queen Eternal"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let third: Input.actor = {id: "10000003", name: "Third"}
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let driver = (~language="en", ()) => {
  let run = createDriver(entry, "queen-eternal", Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4B2")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": JobIds.jobIds.pld->Int.toFloat,
    }),
  )->ignore
  run
}
let marker = (id, target: Input.actor, ~data0="0000", ()) => {
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:${Driver.text(data0)}:0000:0000`
}
let start = (run: Driver.driver) => {
  run.log(100.0, "260 104:0:0:1:0")->ignore
  run.log(200.0, "260 104:0:1:0:1")
}
check(
  "queen-eternal",
  "forecasts repeated Force blocks until Virtual Shift selects Castellation",
  () => {
    let run = driver()
    equal(
      timelineFrame(start(run))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("queen/opening"),
    )
    let wait =
      timelineFrame(run.tick(307000.0))->Option.getOrThrow(
        ~message="Missing Queen Eternal opening timeline",
      )
    let forecast = TimelineRuntime.project(wait, {horizonMs: 12000.0, maxRows: 5.0})
    equal(
      forecast.rows
      ->Array.find(({eventId}) => eventId->String.endsWith("/legitimate-force-1-2481"))
      ->Option.map(row => row.remainingMs),
      Some(1800.0),
    )
    let shift = run.log(310000.0, Input.cast("8EFF", boss, None, None))
    equal(
      timelineFrame(shift)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("queen/castellation"),
    )
    partial(
      at(run.upcoming(), 0),
      {"id": "queen/castellation/virtual-shift-4047", "remainingMs": 4700.0},
    )
    equal(run.upcoming()->Array.some(({id}) => id->String.includes("castellation-hold")), false)
  },
)

check(
  "queen-eternal",
  "uses the same Authority cast ID for both schedules based on progression",
  () => {
    let run = driver()
    run.log(1000.0, Input.cast("8EFF", boss, None, None))->ignore
    let cast = Input.cast("9A6B", boss, None, None)
    let first = run.log(105000.0, cast)
    equal(
      timelineFrame(first)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("queen/first-authority"),
    )
    partial(
      at(run.upcoming(), 0),
      {"id": "queen/first-authority/absolute-authority-pre-cast-6000", "remainingMs": 18700.0},
    )
    equal(
      timelineFrame(run.log(108000.0, cast))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("queen/first-authority"),
    )
    equal(
      timelineFrame(run.log(210000.0, Input.action("8F16", boss, None)))->Option.flatMap(frame =>
        frame.TimelineState.phaseId
      ),
      Some("queen/authority-hold"),
    )
    equal(remaining(run, "/coronation-6991"), Some(7200.0))
    equal(
      timelineFrame(run.log(370000.0, cast))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("queen/second-authority"),
    )
    partial(
      at(run.upcoming(), 0),
      {"id": "queen/second-authority/absolute-authority-pre-cast-9187", "remainingMs": 18700.0},
    )
  },
)

check(
  "queen-eternal",
  "accepts a second Authority in the early window before the hold starts",
  () => {
    let run = driver()
    start(run)->ignore
    let cast = Input.cast("9A6B", boss, None, None)
    equal(
      timelineFrame(run.log(100000.0, cast))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("queen/first-authority"),
    )
    equal(
      timelineFrame(run.log(188699.0, cast))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("queen/first-authority"),
    )
    equal(
      timelineFrame(run.log(188700.0, cast))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("queen/second-authority"),
    )
  },
)

[
  ("9A5F", "queen/first-authority", "/authority-s-hold-6145", 3900.0),
  ("8F13", "queen/second-authority", "/untargetable-9288", 700.0),
  ("8EFE", "queen/opening", "/coronation-1210", 8100.0),
  ("8EFF", "queen/castellation", "/castellation-1-4128", 8100.0),
]->Array.forEach(((id, phase, next, remainingMs)) =>
  check(
    "queen-eternal",
    `recovers ${id} without treating the shared Authority cast as a checkpoint`,
    () => {
      let run = driver(~language="ko", ())
      let source: Input.actor = {...boss, name: "이터널 퀸"}
      equal(running(run.log(100.0, Input.cast("9A6B", source, None, None))), Some(false))
      let hit = Input.action(id, source, None)->String.replaceRegExp(/^21\|/, "22|")
      equal(
        timelineFrame(run.log(1000.0, hit))->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some(phase),
      )
      equal(remaining(run, next), Some(remainingMs))
    },
  )
)

check(
  "queen-eternal",
  "uses Morning Stars to recover the finale and corrects the late Diadem loop",
  () => {
    let run = driver()
    let finale =
      timelineFrame(run.log(1000.0, Input.action("98DE", boss, None)))->Option.getOrThrow(
        ~message="Missing Queen Eternal opening timeline",
      )
    equal(finale.TimelineState.phaseId, Some("queen/finale"))
    let forecast = TimelineRuntime.project(finale, {horizonMs: 95000.0, maxRows: 6.0})
    equal(
      forecast.rows
      ->Array.find(({eventId}) => eventId->String.endsWith("/targetable-10108"))
      ->Option.map(row => row.remainingMs),
      Some(79000.0),
    )
    run.log(90200.0, Input.action("9C7A", boss, None))->ignore
    run.log(137800.0, Input.action("9C7A", boss, None))->ignore
    let repeated = run.log(204000.0, Input.action("9C7A", boss, None))
    equal(timelineFrame(repeated)->Option.flatMap(frame => frame.TimelineState.timelineError), None)
    equal(remaining(run, "/royal-banishment-aoe-x5-10939"), Some(25300.0))
  },
)

[
  ("8F1E", "global.goRight"),
  ("8F1F", "global.rightThenLeft"),
  ("8F20", "global.goLeft"),
  ("8F21", "global.leftThenRight"),
]->Array.forEach(((id, key)) =>
  check("queen-eternal", `announces both cleaves with the first ${id} cast`, () => {
    partial(
      driver().log(100.0, Input.cast(id, boss, None, None)).alerts,
      [{"messageKey": key, "dueMs": 100.0, "severity": "alert"}],
    )
  })
)

[
  ("04000100", "global.goRight"),
  ("08000100", "frontCorner"),
  ("10000100", "global.goLeft"),
]->Array.forEach(((flags, messageKey)) =>
  check(
    "queen-eternal",
    `uses Aethertithe's map-effect flag ${flags} to call the safe area`,
    () => {
      let run = driver()
      partial(
        run.log(100.0, `257 101:800375A9:${flags}:02:F3:0000`).alerts,
        [{"messageKey": messageKey, "dueMs": 100.0, "severity": "alert"}],
      )
    },
  )
)

check(
  "queen-eternal",
  "uses a personal levitation buff first and earlier system notices on subsequent Castellation casts",
  () => {
    let run = driver()
    let (first, late) = Input.twoTargetRows("8F05", boss, "0011")
    equal(run.log(100.0, "SystemLogMessage 29:80000000:2940:0:0:0").alerts, [])
    partial(
      run.log(200.0, Input.gain("EE6", boss, player, None, None)).alerts,
      [{"messageKey": "floating", "dueMs": 200.0}],
    )
    partial(run.log(300.0, first).alerts, [{"messageKey": "middleWindows", "dueMs": 300.0}])
    partial(
      run.log(400.0, "SystemLogMessage 29:80000000:2940:0:0:0").alerts,
      [{"messageKey": "falling", "dueMs": 400.0}],
    )
    equal(run.log(450.0, Input.gain("EE6", boss, player, None, None)).alerts, [])
    equal(run.log(480.0, late).alerts, [])
    partial(
      run.log(500.0, Input.action("8F05", boss, None)).alerts,
      [{"messageKey": "groundWindows", "dueMs": 500.0}],
    )
    partial(
      run.log(600.0, "SystemLogMessage 29:80000000:2941:0:0:0").alerts,
      [{"messageKey": "floating", "dueMs": 600.0}],
    )
    partial(
      run.log(700.0, Input.action("8F05", boss, None)).alerts,
      [{"messageKey": "middleWindows", "dueMs": 700.0}],
    )
  },
)

check(
  "queen-eternal",
  "matches Divide and Conquer on the player ID in the boss marker's data word",
  () => {
    let run = driver()
    equal(run.log(100.0, marker("0209", player, ~data0=other.id, ())).alerts, [])
    equal(run.log(200.0, marker("0209", boss, ~data0=other.id, ())).alerts, [])
    equal(run.log(300.0, marker("0209", boss, ())).alerts, [])
    partial(
      run.log(400.0, marker("0209", boss, ~data0=player.id, ())).alerts,
      [{"messageKey": "global.spread", "dueMs": 400.0, "severity": "info"}],
    )
  },
)

[
  ("en", "Gaze -- look away from Other"),
  ("ko", "시선징 -- Other에게서 뒤돌기"),
]->Array.forEach(((language, text)) =>
  checkAsync(
    "queen-eternal",
    `announces the other gaze target five seconds before expiry in ${language}`,
    async () => {
      let run = driver(~language, ())
      let effect = Input.gain("EE7", boss, player, Some("00"), Some(12.0))
      partial(run.log(100.0, effect).alerts, [{"messageKey": "gazeLater", "dueMs": 100.0}])
      equal(run.log(150.0, effect).alerts, [])
      run.log(200.0, Input.gain("EE7", boss, other, Some("00"), Some(12.0)))->ignore
      equal(run.tick(7099.0).alerts, [])
      let alert = at(run.tick(7100.0).alerts, 0)
      partial(
        alert,
        {
          "messageKey": "gazeOnYou",
          "speechKey": "gazeOnYou",
          "severity": "alarm",
          "dueMs": 7100.0,
          "values": {"target": "Other"},
        },
      )
      let i18n = await ContentRuntime.createI18n(language, entry.catalogs)
      equal(translatedMessage(i18n, "gazeOnYou", Some({values: ?renderValues(alert)})), Some(text))
    },
  )
)

check(
  "queen-eternal",
  "lists both gaze targets for spectators and avoids naming a missed partner",
  () => {
    let run = driver()
    run.log(100.0, Input.gain("EE7", boss, other, Some("00"), Some(6.0)))->ignore
    run.log(150.0, Input.gain("EE7", boss, other, Some("00"), Some(5.95)))->ignore
    run.log(200.0, Input.gain("EE7", boss, third, Some("00"), Some(6.0)))->ignore
    partial(
      run.tick(1100.0).alerts,
      [{"messageKey": "gazeFromOthers", "values": {"target": "Other, Third"}}],
    )
    run.log(6000.0, Input.gain("EE7", boss, player, Some("00"), Some(6.0)))->ignore
    partial(run.tick(7000.0).alerts, [{"messageKey": "lookAway", "severity": "alarm"}])
  },
)

check(
  "queen-eternal",
  "warns of the personal acceleration bomb and stops actions four seconds before it expires",
  () => {
    let run = driver()
    equal(run.log(100.0, Input.gain("1022", boss, other, Some("00"), Some(12.0))).alerts, [])
    partial(
      run.log(200.0, Input.gain("1022", boss, player, Some("00"), Some(12.0))).alerts,
      [{"messageKey": "bombSoon", "severity": "info", "dueMs": 200.0}],
    )
    equal(run.tick(8199.0).alerts, [])
    partial(
      run.tick(8200.0).alerts,
      [{"messageKey": "stopEverything", "severity": "alarm", "dueMs": 8200.0}],
    )
    run.log(10000.0, Input.gain("1022", boss, player, Some("00"), Some(12.0)))->ignore
    run.log(10100.0, wipe)->ignore
    equal(run.tick(18500.0).alerts, [])
  },
)

check("queen-eternal", "announces only remaining gaze targets and clears a cancelled group", () => {
  let run = driver()
  let personal = Input.gain("EE7", boss, player, Some("00"), Some(12.0))
  let removePersonal = "StatusRemove 1E:EE7:Effect:0.00:40000001:Queen Eternal:10000001:Player:00:50000:50000"
  run.log(100.0, personal)->ignore
  run.log(200.0, Input.gain("EE7", boss, other, Some("00"), Some(12.0)))->ignore
  run.log(300.0, removePersonal)->ignore
  partial(
    run.tick(7100.0).alerts,
    [{"messageKey": "gazeFromOthers", "values": {"target": "Other"}}],
  )
  run.log(15000.0, personal)->ignore
  run.log(16000.0, removePersonal)->ignore
  equal(run.tick(22000.0).alerts, [])
  partial(run.log(30000.0, personal).alerts, [{"messageKey": "gazeLater"}])
})
