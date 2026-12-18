open EncounterTimelineScenario
let entry = registration("dt-raid-r12n")
let registration = entry
let boss: Input.actor = {id: "40000001", name: "Lindwurm"}
let transition = "Director 21:80000000:80000027:10:02:330A:00"
let driver = (~language="en", ()) => {
  let run = createDriver(registration, "r12n", Some(language), None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "52E"}))->ignore
  run
}
[
  (93999.0, false),
  (94000.0, true),
  (252999.0, true),
  (253000.0, false),
  (253001.0, false),
  (261399.0, false),
  (261400.0, true),
  (348899.0, true),
  (348900.0, false),
  (348901.0, false),
]->Array.forEach(((fightMs, enters)) =>
  check("r12n", `honors the source enrage window boundary at ${Driver.text(fightMs)} ms`, () => {
    let run = driver()
    run.log(0.0, "260 104:1:0:1:1")->ignore
    run.log(1.0, "260 104:1:1:1:1")->ignore
    let frame =
      timelineFrame(
        run.log(fightMs +. 1.0, Input.cast("B492", boss, None, None)),
      )->Option.getOrThrow(~message="Missing raid timeline")
    equal(frame.TimelineState.phaseId, Some(enters ? "p1/enrage" : "p1/opening"))
    equal(run.failures, [])
  })
)

[
  ("en", "Lindwurm", "Away from snakes, platform breaking"),
  ("ko", "린드블룸", "뱀에서 멀어지기, 바닥 부서짐"),
]->Array.forEach(((language, name, text)) =>
  checkAsync(
    "r12n",
    `retains Fission guidance after the phase-one checkpoint in ${language}`,
    async () => {
      let run = driver(~language, ())
      run.log(1000.0, Input.action("B7C6", {...boss, name}, None))->ignore
      equal(remaining(run, "/feral-fission-1613"), Some(13000.0))
      let alert = EncounterScenario.at(
        run.log(2000.0, Input.action("B478", {...boss, name}, None)).alerts,
        0,
      )
      partial(
        alert,
        {
          "messageKey": "fission",
          "speechKey": "fission",
          "severity": "info",
          "dueMs": 2000.0,
          "durationMs": 6000.0,
        },
      )
      let locale = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translated(locale, "fission", None), Some(text))
      run.log(2100.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
      equal(run.upcoming(), [])
    },
  )
)

[("en", "Get Right/East =>"), ("ko", "오른쪽/동쪽 =>")]->Array.forEach(((language, text)) =>
  checkAsync(
    "r12n",
    `retains delayed phase-two guidance after cold recovery in ${language}`,
    async () => {
      let run = driver(~language, ())
      run.log(1000.0, transition)->ignore
      equal(remaining(run, "/targetable-10202"), Some(20200.0))
      run.log(2000.0, "263 107:40000001:BBDF:90:100:0:0")->ignore
      equal(run.tick(10999.0).alerts, [])
      partial(
        run.tick(11000.0).alerts,
        [
          {
            "messageKey": "east",
            "speechKey": "east",
            "severity": "info",
            "dueMs": 11000.0,
            "durationMs": 6800.0,
          },
        ],
      )
      let locale = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translated(locale, "east", None), Some(text))
      run.log(11100.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
      equal(run.upcoming(), [])
      equal(run.failures, [])
    },
  )
)

[20000.0, 140000.0]->Array.forEach(at =>
  check(
    "r12n",
    `switches to the soft enrage on B492 at ${Driver.text(at)} ms after recovery`,
    () => {
      let run = driver()
      equal(
        timelineFrame(run.log(1000.0, Input.action("B7C6", boss, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some("p1/opening"),
      )
      equal(
        timelineFrame(run.log(at, Input.cast("B492", boss, None, None)))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some("p1/enrage"),
      )
      let next =
        timelineFrame(
          run.log(at +. 63000.0, Input.cast("B492", boss, None, None)),
        )->Option.getOrThrow(~message="Missing raid timeline")
      equal(next.TimelineState.phaseId, Some("p1/enrage"))
      equal(
        Some(next.TimelineState.clocks)->Option.map(
          values => values->Array.some(({originMs}) => originMs == at +. 63000.0),
        ),
        true,
      )
      equal(
        timelineFrame(run.log(at +. 64000.0, transition))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        ),
        Some("p2/main"),
      )
    },
  )
)

check("r12n", "repeats the normal sequence while B492 has not been seen", () => {
  let run = driver()
  run.log(1000.0, Input.action("B7C6", boss, None))->ignore
  equal(
    timelineFrame(run.log(200500.0, Input.cast("B478", boss, None, None)))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("p1/repeat"),
  )
  equal(
    timelineFrame(run.log(250000.0, Input.cast("B492", boss, None, None)))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("p1/enrage"),
  )
})

check("r12n", "recovers into phase two only with the matching Director command and payload", () => {
  let run = driver()
  run.log(1000.0, "Director 21:80000000:80000026:10:02:330A:00")->ignore
  equal(running(run.session), Some(false))
  run.log(1500.0, "Director 21:80000000:80000027:15:02:330A:00")->ignore
  equal(running(run.session), Some(false))
  equal(
    timelineFrame(run.log(2000.0, transition))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("p2/main"),
  )
  let second =
    timelineFrame(run.log(62800.0, Input.action("BBD9", boss, None)))->Option.getOrThrow(
      ~message="Missing raid timeline",
    )
  equal(second.TimelineState.loops->Array.get(0)->Option.map(item => item.iteration), Some(1))
  equal(second.TimelineState.timelineError, None)
})

check("r12n", "waits 300 ms to distinguish the burst blob patterns", () => {
  let run = driver()
  run.log(100.0, "273 111:40000010:019D:10:20:0:0")->ignore
  run.log(200.0, "273 111:40000011:019D:10:20:0:0")->ignore
  run.log(250.0, "273 111:40000012:019D:10:20:0:0")->ignore
  equal(run.tick(399.0).alerts, [])
  partial(
    run.tick(400.0).alerts,
    [{"messageKey": "moveAway", "dueMs": 400.0, "durationMs": 6600.0}],
  )
})

check("r12n", "does not enter soft enrage in the gap between the two source windows", () => {
  let run = driver()
  run.log(1000.0, Input.action("B7C6", boss, None))->ignore
  equal(
    timelineFrame(run.log(109000.0, Input.cast("B492", boss, None, None)))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("p1/opening"),
  )
})

check("r12n", "uses both observed head positions and drops an incomplete pair", () => {
  let run = driver()
  run.log(100.0, "271 10F:40000010:0:00:00:80:100:0")->ignore
  run.log(200.0, "273 111:40000010:0197:11D3:0:0:0")->ignore
  equal(run.log(300.0, "273 111:40000011:0197:11D3:0:0:0").alerts, [])
  run.log(400.0, "271 10F:40000011:0:00:00:120:100:0")->ignore
  run.log(500.0, "273 111:40000010:0197:11D3:0:0:0")->ignore
  partial(
    run.log(600.0, "273 111:40000011:0197:11D3:0:0:0").alerts,
    [{"messageKey": "middle", "dueMs": 600.0, "durationMs": 7000.0}],
  )
})

check("r12n", "waits for a different head after a repeated animation", () => {
  let run = driver()
  run.log(100.0, "271 10F:4000001A:0:00:00:80:100:0")->ignore
  run.log(110.0, "271 10F:4000001B:0:00:00:120:100:0")->ignore
  run.log(200.0, "273 111:4000001A:0197:11D3:0:0:0")->ignore
  equal(run.log(300.0, "273 111:4000001a:0197:11D3:0:0:0").alerts, [])
  partial(
    run.log(400.0, "273 111:4000001B:0197:11D3:0:0:0").alerts,
    [{"messageKey": "middle", "dueMs": 400.0}],
  )
})

check("r12n", "closes phase-one observations and pending warnings when phase two begins", () => {
  let run = driver()
  run.log(0.0, "260 104:1:0:1:1")->ignore
  run.log(1.0, "260 104:1:1:1:1")->ignore
  run.log(100.0, Input.action("B11B", boss, None))->ignore
  run.log(110.0, "271 10F:40000010:0:00:00:80:100:0")->ignore
  run.log(120.0, "271 10F:40000011:0:00:00:120:100:0")->ignore
  run.log(130.0, "273 111:40000010:0197:11D3:0:0:0")->ignore
  run.log(200.0, "273 111:40000010:019D:10:20:0:0")->ignore
  let samePhase = run.log(225.0, "Director 21:80000000:80000027:15:02:330A:00")
  equal(
    timelineFrame(samePhase)->Option.flatMap(frame => frame.TimelineState.phaseId),
    Some("p1/opening"),
  )
  partial(samePhase.sharedState, {"blobs": 1.0, "firstHead": "40000010"})
  let phaseTwo = run.log(250.0, transition)
  equal(
    timelineFrame(phaseTwo)->Option.flatMap(frame => frame.TimelineState.phaseId),
    Some("p2/main"),
  )
  equal(phaseTwo.sharedState, {"blobs": 0.0, "firstHead": Null.null})
  equal(run.log(300.0, "273 111:40000011:0197:11D3:0:0:0").alerts, [])
  equal(run.tick(500.0).alerts, [])
  equal(run.tick(3100.0).alerts, [])
  equal(run.failures, [])
})

check(
  "r12n",
  "preserves a pending phase-two warning across a repeated phase transition packet",
  () => {
    let run = driver()
    run.log(250.0, transition)->ignore
    run.log(3200.0, "263 107:40000001:BBDF:90:100:0:0")->ignore
    run.log(3300.0, transition)->ignore
    equal(run.tick(12199.0).alerts, [])
    partial(
      run.tick(12200.0).alerts,
      [{"messageKey": "east", "dueMs": 12200.0, "durationMs": 6800.0, "severity": "info"}],
    )
    equal(run.failures, [])
  },
)

[("B11B", "NW"), ("B11C", "SE")]->Array.forEach(((id, dir)) =>
  check("r12n", `keeps the normal ${id} Coil warning at three seconds`, () => {
    let run = driver()
    let (first, late) = Input.twoTargetRows(id, boss, "0012")
    run.log(100.0, first)->ignore
    run.log(150.0, late)->ignore
    equal(run.tick(3099.0).alerts, [])
    partial(
      run.tick(3100.0).alerts,
      [{"messageKey": "coil", "dueMs": 3100.0, "durationMs": 6100.0, "values": {"dir": dir}}],
    )
    equal(run.tick(3150.0).alerts, [])
  })
)
