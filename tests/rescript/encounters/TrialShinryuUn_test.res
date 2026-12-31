open EncounterTimelineScenario
type wingCase = {first: string, second: string, key: string}
type busterCase = {job: float, target: Input.actor, key: string, severity: string}
let registration = registration("dt-trial-shinryu-un")
let entry = registration
let boss: Input.actor = {id: "40000001", name: "Shinryu"}
let right: Input.actor = {id: "40000002", name: "Right Wing"}
let left: Input.actor = {id: "40000003", name: "Left Wing"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let driver = (~job=JobIds.jobIds.pld->Int.toFloat, ~language="en", ()) => {
  let run = createDriver(entry, "shinryu", Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "55C")))->ignore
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
let marker = (id, target: Input.actor) => {
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:0000:0000:0000`
}
check("shinryu-un", "starts on combat entry and transfers each clock on the observed cast", () => {
  let run = driver(~job=JobIds.jobIds.whm->Int.toFloat, ~language="ko", ())
  let shinryu: Input.actor = {...boss, name: "신룡"}
  equal(running(run.log(10.0, "260 104:0:1:0:1")), Some(false))
  run.log(50.0, "260 104:0:0:1:0")->ignore
  equal(
    timelineFrame(run.log(100.0, "260 104:0:1:0:1"))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("fight/elements"),
  )
  equal(
    timelineFrame(
      run.log(120000.0, Input.cast("C443", shinryu, None, None)),
    )->Option.flatMap(frame => frame.TimelineState.phaseId),
    Some("fight/adds"),
  )
  equal(remaining(run, "/dark-matter-5030"), Some(3000.0))
  equal(
    timelineFrame(
      run.log(190000.0, Input.cast("C440", shinryu, None, None)),
    )->Option.flatMap(frame => frame.TimelineState.phaseId),
    Some("fight/tail"),
  )
  let last = run.log(390000.0, Input.cast("C47B", shinryu, None, None))
  partial(last.alerts, [{"messageKey": "noMoreHeals", "dueMs": 390000.0}])
  equal(
    timelineFrame(last)->Option.flatMap(frame => frame.TimelineState.phaseId),
    Some("fight/wings"),
  )
})

check(
  "shinryu-un",
  "forecasts generic wing impacts from a late entry and keeps the observed order separate",
  () => {
    let run = driver()
    let frame =
      timelineFrame(run.log(1000.0, Input.cast("C47B", boss, None, None)))->Option.getOrThrow(
        ~message="Missing Shinryu timeline",
      )

    let forecast = TimelineRuntime.project(frame, {horizonMs: 70000.0, maxRows: 10.0})
    equal(frame.TimelineState.phaseId, Some("fight/wings"))
    equal(
      forecast.rows->Array.map(({eventId, remainingMs}) => (eventId, remainingMs)),
      [
        ("fight/wings/first-wing-10850", 39000.0),
        ("fight/wings/second-wing-10900", 44000.0),
        ("fight/wings/tidal-wave-11160", 70000.0),
      ],
    )
  },
)

[("en", "Akh Morn on Other"), ("ko", "\"Other\" 아크몬")]->Array.forEach(((language, text)) =>
  checkAsync("shinryu-un", `renders the Akh Morn target in ${language}`, async () => {
    let alert = driver(~job=JobIds.jobIds.pld->Int.toFloat, ~language, ()).log(
      100.0,
      Input.cast("C44F", boss, Some(other), None),
    )
    partial(
      alert.alerts,
      [
        {
          "messageKey": "akhMornOn",
          "values": {"player": "Other"},
          "severity": "alert",
          "dueMs": 100.0,
        },
      ],
    )
    let i18n = await ContentRuntime.createI18n(language, entry.catalogs)
    equal(
      translatedMessage(
        i18n,
        "akhMornOn",
        Some({values: ?alertValues(alert.alerts->Array.get(0))}),
      ),
      Some(text),
    )
  })
)

[
  ("C43A", "fight/elements", "tethers-364", 15100.0),
  ("C443", "fight/adds", "tap-button-or-else-5130", 10000.0),
  ("C440", "fight/tail", "tail-spit-8131", 7100.0),
]->Array.forEach(((id, phase, next, delay)) =>
  check("shinryu-un", `recovers from the ${id} action when the cast was missed`, () => {
    let run = driver()
    equal(
      timelineFrame(run.log(1000.0, Input.action(id, boss, None)))->Option.flatMap(
        frame => frame.TimelineState.phaseId,
      ),
      Some(phase),
    )
    equal(remaining(run, "/" ++ next), Some(delay))
  })
)

checkAsync(
  "shinryu-un",
  "keeps phase-specific wing advice and the exact Levinbolt follow-up delay",
  async () => {
    let run = driver(~job=JobIds.jobIds.pld->Int.toFloat, ~language="ko", ())
    partial(
      run.log(100.0, Input.cast("C444", right, None, None)).alerts,
      [{"messageKey": "stackInWater", "dueMs": 100.0, "durationMs": 7000.0}],
    )
    run.log(1000.0, Input.action("C440", boss, None))->ignore
    run.log(1100.0, Input.action("C43A", boss, None))->ignore
    partial(
      run.log(1150.0, Input.cast("C481", right, None, None)).alerts,
      [{"messageKey": "stopToGetFrozen", "dueMs": 1150.0, "durationMs": 7000.0}],
    )
    partial(
      run.log(1200.0, Input.cast("C482", right, Some(right), None)).alerts,
      [{"messageKey": "baitBoltKeepMoving", "dueMs": 1200.0, "durationMs": 7000.0}],
    )
    equal(run.tick(10699.0).alerts, [])
    partial(
      run.tick(10700.0).alerts,
      [{"messageKey": "moveAway", "severity": "alarm", "dueMs": 10700.0}],
    )
    let i18n = await ContentRuntime.createI18n("ko", entry.catalogs)
    equal(translated(i18n, "stopToGetFrozen", None), Some("멈춰서 얼기"))
  },
)

check("shinryu-un", "uses a tail-only wing ability when joining without phase observations", () => {
  let run = driver()
  partial(
    run.log(100.0, Input.cast("C481", right, None, None)).alerts,
    [{"messageKey": "stopToGetFrozen", "dueMs": 100.0}],
  )
  partial(
    run.log(200.0, Input.cast("C482", right, Some(right), None)).alerts,
    [{"messageKey": "baitBoltKeepMoving", "dueMs": 200.0}],
  )
  partial(run.tick(9700.0).alerts, [{"messageKey": "moveAway", "dueMs": 9700.0}])
})

(
  [
    {
      job: JobIds.jobIds.pld->Int.toFloat,
      target: player,
      key: "global.tankBusterOnYou",
      severity: "alert",
    },
    {job: JobIds.jobIds.pld->Int.toFloat, target: other, key: "global.tankSwap", severity: "alarm"},
    {
      job: JobIds.jobIds.whm->Int.toFloat,
      target: other,
      key: "global.tankBusterOnPlayer",
      severity: "alert",
    },
    {
      job: JobIds.jobIds.drg->Int.toFloat,
      target: boss,
      key: "global.tankBuster",
      severity: "alert",
    },
  ]: array<busterCase>
)->Array.forEach(({job, target, key, severity}) =>
  check(
    "shinryu-un",
    `keeps the Tera Slash response for ${Driver.text(job)} targeting ${target.name}`,
    () => {
      partial(
        driver(~job, ()).log(100.0, Input.cast("C478", boss, Some(target), None)).alerts,
        [{"messageKey": key, "severity": severity, "dueMs": 100.0}],
      )
    },
  )
)

(
  [
    {
      first: Input.cast("C47D", left, None, None),
      second: Input.cast("C47E", right, None, None),
      key: "killLeftFirst",
    },
    {
      first: Input.cast("C47E", right, None, None),
      second: Input.cast("C47D", left, None, None),
      key: "killRightFirst",
    },
  ]: array<wingCase>
)->Array.forEach(({first, second, key}) =>
  check(
    "shinryu-un",
    `announces ${Driver.text(key)} only for the first wing after each wipe`,
    () => {
      let run = driver()
      run.log(1000.0, Input.cast("C47B", boss, None, None))->ignore
      partial(run.log(5000.0, first).alerts, [{"messageKey": key, "dueMs": 5000.0}])
      equal(run.log(5100.0, first).alerts, [])
      equal(run.log(10000.0, second).alerts, [])
      run.log(11000.0, wipe)->ignore
      equal(run.upcoming(), [])
      equal(run.log(13000.0, second).alerts->Array.length, 1)
    },
  )
)

check("shinryu-un", "resolves delayed chains against the phase at delivery", () => {
  let run = driver()
  run.log(100.0, marker("0061", player))->ignore
  run.log(300.0, Input.cast("C440", boss, None, None))->ignore
  equal(run.tick(3899.0).alerts, [])
  partial(
    run.tick(3900.0).alerts,
    [{"messageKey": "breakTethersThenStack", "dueMs": 3900.0, "severity": "info"}],
  )
})

check(
  "shinryu-un",
  "waits for distinct Earthshaker targets and resets the pair after a wipe",
  () => {
    let run = driver()
    equal(run.log(100.0, marker("0028", player)).alerts, [])
    equal(run.log(150.0, marker("0028", player)).alerts, [])
    partial(
      run.log(200.0, marker("0028", other)).alerts,
      [{"messageKey": "earthshakerOnYou", "severity": "alarm", "dueMs": 200.0}],
    )
    run.log(300.0, marker("0028", other))->ignore
    run.log(400.0, wipe)->ignore
    equal(run.log(500.0, marker("0028", player)).alerts, [])
  },
)

[
  ("-29.98", "-15.05", Some("leanWest")),
  ("-30.01", "-24.98", Some("leanEast")),
  ("", "-15", None),
  ("-28", "-15", None),
]->Array.forEach(((x, y, key)) =>
  check("shinryu-un", `uses the icicle's action position ${x}/${y}`, () => {
    let run = driver()
    let fields = Input.action("C44B", {id: "40000004", name: "Icicle"}, None)->String.split("|")
    fields->Array.setUnsafe(40, x)
    fields->Array.setUnsafe(41, y)
    equal(
      run.log(100.0, fields->Array.join("|")).alerts->Array.map(({messageKey}) => messageKey),
      key->Option.mapOr([], key => [key]),
    )
  })
)

check("shinryu-un", "only phase advancement discards a pending Earthshaker", () => {
  let run = driver()
  equal(run.log(100.0, marker("0028", player)).alerts, [])
  run.log(200.0, Input.cast("C440", boss, None, None))->ignore
  equal(run.log(300.0, marker("0028", other)).alerts, [])
  run.log(400.0, Input.action("C440", boss, None))->ignore
  run.log(500.0, Input.action("C43A", boss, None))->ignore
  partial(run.log(600.0, marker("0028", player)).alerts, [{"messageKey": "earthshakerOnYou"}])
})
