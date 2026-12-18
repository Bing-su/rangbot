open EncounterTimelineScenario
type boundaryCase = {boundary: float, previousHit: float}
type recoveryCase = {
  name: string,
  language: string,
  action: string,
  target: string,
  next: string,
  delay: float,
}
type routeCase = {
  first: string,
  second: string,
  path: string,
  call: string,
  followup: string,
  waits: float,
}
let registration = registration("dt-trial-tsukuyomi-un")
let entry = registration
let boss: Input.actor = {id: "40000001", name: "Tsukuyomi"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let driver = (~job=JobIds.jobIds.pld->Int.toFloat, ~language="en", ()) => {
  let run = createDriver(entry, "tsukuyomi", Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "526")))->ignore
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
let start = (run: Driver.driver) => {
  equal(running(run.log(10.0, "260 104:0:1:0:1")), Some(false))
  run.log(50.0, "260 104:0:0:1:0")->ignore
  let frame =
    timelineFrame(run.log(100.0, "260 104:0:1:0:1"))->Option.getOrThrow(
      ~message="Missing Tsukuyomi timeline",
    )

  frame
}
(
  [
    {
      first: "B130",
      second: "B131",
      path: "lead-first",
      call: "global.stackMarker",
      followup: "lead-of-the-underworld-2104",
      waits: 10400.0,
    },
    {
      first: "B131",
      second: "B130",
      path: "steel-first",
      call: "global.rolePositions",
      followup: "steel-of-the-underworld-1-5108",
      waits: 10800.0,
    },
  ]: array<routeCase>
)->Array.forEach(({first, second, path, call, followup, waits}) =>
  check(
    "tsukuyomi-un",
    `selects ${Driver.text(path)} once, then enters adds from the observed Nightbloom`,
    () => {
      let run = driver()
      let opened = start(run)
      equal(
        TimelineRuntime.project(
          opened,
          {horizonMs: 50000.0, maxRows: 25.0},
        ).alternatives->Array.length,
        2,
      )
      let selected = run.log(22000.0, Input.cast(first, boss, None, None))
      equal(
        timelineFrame(selected)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("opening/main/nightfall/" ++ Driver.text(path)),
      )
      partial(selected.alerts, [{"messageKey": call, "dueMs": 22000.0}])
      equal(remaining(run, "/" ++ Driver.text(followup)), Some(waits))
      equal(
        timelineFrame(run.log(42000.0, Input.cast(second, boss, None, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        timelineFrame(selected)->Option.flatMap(frame => frame.TimelineState.phaseId),
      )
      let adds = run.log(83000.0, Input.cast("B13B", boss, None, None))
      equal(
        timelineFrame(adds)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("adds/waves"),
      )
      equal(remaining(run, "/nightbloom-8059"), Some(5900.0))
    },
  )
)

(
  [
    {
      name: "Tsukuyomi",
      language: "en",
      action: "B15C",
      target: "moon/crescent",
      next: "targetable-11199",
      delay: 5800.0,
    },
    {
      name: "츠쿠요미",
      language: "ko",
      action: "B15E",
      target: "final/rotation",
      next: "bright-blade-dark-blade-13795",
      delay: 17300.0,
    },
  ]: array<recoveryCase>
)->Array.forEach(({name, language, action, target, next, delay}) =>
  check(
    "tsukuyomi-un",
    `recovers the ${Driver.text(target)} clock from ${Driver.text(action)} in ${Driver.text(
        language,
      )}`,
    () => {
      let run = driver(~job=JobIds.jobIds.pld->Int.toFloat, ~language, ())
      let source: Input.actor = {...boss, name}
      run.log(500.0, Input.action("B130", source, None))->ignore
      equal(run.upcoming(), [])
      equal(
        timelineFrame(run.log(1000.0, Input.action(action, source, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some(target),
      )
      equal(remaining(run, "/" ++ Driver.text(next)), Some(delay))
    },
  )
)

(
  [{boundary: 17750.0, previousHit: 17000.0}, {boundary: 18300.0, previousHit: 18000.0}]: array<
    boundaryCase,
  >
)->Array.forEach(({boundary, previousHit}) =>
  check(
    "tsukuyomi-un",
    `retains the enrage loop and syncs an observed boundary at ${Driver.text(boundary)}`,
    () => {
      let run = driver()
      run.log(1000.0, Input.cast("B154", boss, None, None))->ignore
      partial(
        timelineFrame(run.tick(8000.0))->Option.map(frame => frame.TimelineState.cues),
        [
          {"dueMs": 6000.0, "eventId": "final/enrage/lunacy-15934"},
          {"dueMs": 8000.0, "eventId": "final/lunacy-loop/lunacy-15954"},
        ],
      )
      equal(
        timelineFrame(run.tick(previousHit))
        ->Option.map(frame => frame.TimelineState.cues)
        ->Option.flatMap(values => values->Array.at(-1))
        ->Option.map(cue => cue.TimelineState.dueMs),
        Some(previousHit),
      )
      let repeat = run.log(boundary, Input.action("B155", boss, None))
      equal(
        timelineFrame(repeat)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("final/lunacy-loop"),
      )
      equal(timelineFrame(repeat)->Option.flatMap(frame => frame.TimelineState.timelineError), None)
      equal(remaining(run, "/lunacy-15964"), Some(1000.0))
      run.log(19000.0, wipe)->ignore
      equal(run.upcoming(), [])
    },
  )
)

check(
  "tsukuyomi-un",
  "transfers the add schedule to Zenos, then times the crescent from Gosetsu",
  () => {
    let run = driver(~job=JobIds.jobIds.pld->Int.toFloat, ~language="ko", ())
    let source: Input.actor = {...boss, name: "츠쿠요미"}
    run.log(1000.0, Input.cast("B13B", source, None, None))->ignore
    let zenos = run.log(
      90000.0,
      Input.action("B13C", {id: "40000002", name: "제노스의 환영"}, None),
    )
    equal(
      timelineFrame(zenos)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("adds/zenos"),
    )
    equal(remaining(run, "/unmoving-troika-10067"), Some(6700.0))
    let arrival = run.log(
      110000.0,
      Input.action("2CD6", {id: "40000003", name: "고우세츠의 환영"}, None),
    )
    equal(
      timelineFrame(arrival)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("adds/reprieve"),
    )
    equal(
      timelineFrame(run.tick(124099.0))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("adds/reprieve"),
    )
    equal(
      timelineFrame(run.tick(124100.0))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("moon/crescent"),
    )
    equal(remaining(run, "/targetable-11199"), Some(5800.0))
  },
)

check(
  "tsukuyomi-un",
  "recovers an active opening when earlier phase transitions were missed",
  () => {
    let run = driver()
    start(run)->ignore
    run.log(22000.0, Input.cast("B130", boss, None, None))->ignore
    let phase = run.log(120000.0, Input.action("B15C", boss, None))
    equal(
      timelineFrame(phase)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("moon/crescent"),
    )
    let old = run.log(121000.0, Input.cast("B13B", boss, None, None))
    equal(
      timelineFrame(old)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("moon/crescent"),
    )
    equal(remaining(run, "/targetable-11199"), Some(4800.0))
  },
)

[
  ("TargetIcon 1B:10000001:Player:0000:0000:0083:0000:0000:0000", "meteorOnYou", "alarm"),
  ("TargetIcon 1B:10000002:Other:0000:0000:003E:0000:0000:0000", "global.stackMarker", "alert"),
  ("TargetIcon 1B:10000001:Player:0000:0000:0017:0000:0000:0000", "global.spread", "info"),
  ("267 10B:00000000:80034E2B:02CE:4C41:5000:0:2:0:0", "global.aoe", "info"),
]->Array.forEach(((line, key, severity)) =>
  check("tsukuyomi-un", `keeps ${line}'s immediate alert and speech`, () => {
    partial(
      driver().log(100.0, line).alerts,
      [
        {
          "messageKey": key,
          "speechKey": key,
          "severity": severity,
          "dueMs": 100.0,
          "durationMs": 3000.0,
        },
      ],
    )
  })
)

type moonCase = {name: string, language: string, out: string}
(
  [
    {name: "Tsukuyomi", language: "en", out: "Right + Out"},
    {name: "츠쿠요미", language: "ko", out: "오른쪽 + 밖"},
  ]: array<moonCase>
)->Array.forEach(({name, language, out}) =>
  checkAsync(
    "tsukuyomi-un",
    `keeps blade direction and observed moon state separate in ${Driver.text(language)}`,
    async () => {
      let run = driver(~job=JobIds.jobIds.pld->Int.toFloat, ~language, ())
      let source: Input.actor = {...boss, name}
      partial(
        run.log(100.0, Input.cast("B14E", source, None, None)).alerts,
        [{"messageKey": "global.goLeft"}],
      )
      run.log(200.0, Input.gain("5FF", source, source, None, None))->ignore
      partial(
        run.log(300.0, Input.cast("B14F", source, None, None)).alerts,
        [
          {
            "messageKey": "rightAndOut",
            "speechKey": "rightAndOut",
            "severity": "info",
            "dueMs": 300.0,
          },
        ],
      )
      run.log(400.0, Input.gain("600", source, source, None, None))->ignore
      partial(
        run.log(500.0, Input.cast("B14E", source, None, None)).alerts,
        [{"messageKey": "leftAndIn"}],
      )
      let i18n = await ContentRuntime.createI18n(language, entry.catalogs)
      equal(translated(i18n, "rightAndOut", None), Some(out))
    },
  )
)

check(
  "tsukuyomi-un",
  "keeps the first-color guidance and resets the alternating stacks on Selenomancy",
  () => {
    let run = driver()
    let lit = Input.gain("602", boss, player, None, None)
    let shadow = Input.gain("603", boss, player, None, None)
    equal(run.log(50.0, Input.gain("602", boss, other, None, None)).alerts, [])
    partial(run.log(100.0, lit).alerts, [{"messageKey": "moveToBlack", "dueMs": 100.0}])
    [200.0, 300.0, 400.0]->Array.forEach(at => {
      equal(run.log(at, shadow).alerts, [])
    })
    partial(run.log(500.0, shadow).alerts, [{"messageKey": "moveToWhite", "dueMs": 500.0}])
    let (first, late) = Input.twoTargetRows("B169", boss, "1234")
    run.log(600.0, first)->ignore
    partial(run.log(700.0, shadow).alerts, [{"messageKey": "moveToWhite", "dueMs": 700.0}])
    run.log(5700.0, late)->ignore
    equal(run.log(5800.0, lit).alerts, [])
  },
)

type tormentCase = {job: float, target: Input.actor, key: string, severity: string}
(
  [
    {
      job: JobIds.jobIds.pld->Int.toFloat,
      target: player,
      key: "global.tankBusterOnYou",
      severity: "alert",
    },
    {job: JobIds.jobIds.pld->Int.toFloat, target: other, key: "tankSwap", severity: "alarm"},
    {
      job: JobIds.jobIds.whm->Int.toFloat,
      target: other,
      key: "global.tankBusterOnPlayer",
      severity: "alert",
    },
    {job: JobIds.jobIds.drg->Int.toFloat, target: other, key: "outOfFront", severity: "info"},
  ]: array<tormentCase>
)->Array.forEach(({job, target, key, severity}) =>
  check(
    "tsukuyomi-un",
    `keeps Torment's role-based warning (${Driver.text(job)}, ${target.name})`,
    () => {
      partial(
        driver(~job, ()).log(100.0, Input.cast("B16A", boss, Some(target), None)).alerts,
        [{"messageKey": key, "speechKey": key, "severity": severity, "dueMs": 100.0}],
      )
    },
  )
)
