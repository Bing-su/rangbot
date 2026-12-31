open EncounterTimelineScenario
let registration = registration("dt-alliance-jeuno-first-walk")
let encounter = EncounterCompiler.unknown(registration.encounter)
let shadow: Input.actor = {id: "40000001", name: "Shadow Lord"}
let prishe: Input.actor = {id: "40000002", name: "Prishe Of The Distant Chains"}
let zone = Driver.wire(Input.zone(1.0, 0.0, "4E0"))
let player = Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player"))
[("9F4F", "9F4E", "courtWithKeep"), ("9F4E", "9F4F", "courtWithBattlements")]->Array.forEach(((
  first,
  next,
  expected,
)) =>
  check(
    "jeuno-first-walk",
    `consumes the Court combination before the next ${first} to ${next} combination`,
    () => {
      let {frames} = Driver.runEncounter(
        encounter,
        [
          zone,
          Driver.wire(Input.log(2.0, 100.0, Input.cast("9F4C", shadow, None, None))),
          Driver.wire(Input.log(3.0, 100.0, Input.cast(first, shadow, None, None))),
          Driver.wire(Input.tick(4.0, 300.0)),
          Driver.wire(Input.log(5.0, 295400.0, Input.cast("9F4C", shadow, None, None))),
          Driver.wire(Input.log(6.0, 295400.0, Input.cast(next, shadow, None, None))),
          Driver.wire(Input.tick(7.0, 295600.0)),
          Driver.wire(Input.log(8.0, 300000.0, Input.cast("9F4D", shadow, None, None))),
          Driver.wire(Input.tick(9.0, 300200.0)),
        ],
        None,
        None,
      )
      partial(
        EncounterScenario.at(frames, 6).SessionFrame.alerts,
        [{"messageKey": `shadow-lord-burning-court.${expected}`}],
      )
      partial(
        EncounterScenario.at(frames, 8).SessionFrame.alerts,
        [{"messageKey": "shadow-lord-burning-moat.getInCircles"}],
      )
    },
  )
)

[
  (None, 0.0, "arena", 208000.0, [217400.0, 218100.0, 226300.0]),
  (Some("9FE7"), 226300.0, "banishga", 153000.0, [162500.0, 163200.0, 171400.0]),
  (Some("9FF2"), 218100.0, "banish-storm", 103000.0, [113200.0, 113800.0, 122000.0]),
  (Some("9FFA"), 217400.0, "banishga-iv", 111000.0, [120400.0, 121100.0, 129300.0]),
]->Array.forEach(((ability, origin, step, elapsed, expected)) =>
  check(
    "jeuno-first-walk",
    `forecasts three possible casts after Prishe's ${ability->Option.getOr(
        "opening",
      )} block without selecting one`,
    () => {
      let inputs = [
        zone,
        Driver.wire(Input.log(2.0, 0.0, "SystemLogMessage 29:80000001:7DC:0:141E:F")),
      ]
      ability->Option.forEach(
        id =>
          inputs
          ->Array.push(Driver.wire(Input.log(3.0, origin, Input.cast(id, prishe, None, None))))
          ->ignore,
      )
      let run = Driver.runEncounter(encounter, inputs, None, None)
      let current = run.tick(origin +. elapsed)
      let frame = timelineFrame(current)->Option.getOrThrow(~message="Missing timeline fixture")

      let projection = TimelineRuntime.project(frame, {horizonMs: 60000.0, maxRows: 100.0})
      equal(frame.TimelineState.phaseId, Some(`prishe/${step}`))
      equal(
        projection.alternatives->Array.map(
          ({optionId, rows}) => (optionId, EncounterScenario.at(rows, 0).remainingMs),
        ),
        [
          (`prishe/${step}/next/banishga`, EncounterScenario.at(expected, 2) -. elapsed),
          (`prishe/${step}/next/banish-storm`, EncounterScenario.at(expected, 1) -. elapsed),
          (`prishe/${step}/next/banishga-iv`, EncounterScenario.at(expected, 0) -. elapsed),
        ],
      )
      [
        ("banishga-iv", "9FFA", 0, 4700.0, "banishga-iv-130000"),
        ("banish-storm", "9FF2", 1, 3000.0, "banish-storm-120000"),
        ("banishga", "9FE7", 2, 4700.0, "banishga-110000"),
      ]->Array.forEach(
        ((target, id, index, duration, firstEvent)) => {
          let chosen = TimelineReplay.advance(
            frame,
            origin +. EncounterScenario.at(expected, index),
            Some("StartsUsing"),
            Some(dict{"id": id, "source": prishe.name}),
          )
          equal(chosen.TimelineState.phaseId, Some(`prishe/${step}/next/${Driver.text(target)}`))
          equal(
            TimelineRuntime.project(chosen, {horizonMs: 60000.0, maxRows: 100.0}).alternatives,
            [],
          )
          equal(
            chosen.cues->Array.map(({eventId}) => eventId),
            [`prishe/${step}/next/${Driver.text(target)}/cast`],
          )
          let continued = TimelineReplay.advance(
            chosen,
            origin +. EncounterScenario.at(expected, index) +. duration,
            None,
            None,
          )
          equal(continued.TimelineState.phaseId, Some(`prishe/${Driver.text(target)}`))
          equal(
            continued.cues->Array.map(({eventId}) => eventId),
            [`prishe/${Driver.text(target)}/${Driver.text(firstEvent)}`],
          )
        },
      )
    },
  )
)

[
  ("141E", "prishe"),
  ("141F", "fafnir"),
  ("1420", "ark-angels"),
  ("1418", "shadow-lord"),
]->Array.forEach(((place, phase)) =>
  check(
    "jeuno-first-walk",
    `recovers ${place} from the seal at fifteen seconds without resetting on duplicate seals`,
    () => {
      let {frames, session: current} = Driver.runEncounter(
        encounter,
        [
          zone,
          Driver.wire(Input.log(2.0, 20000.0, `SystemLogMessage 29:80000001:7DD:0:${place}:0`)),
          Driver.wire(Input.log(3.0, 20100.0, `SystemLogMessage 29:80000001:7DD:0:${place}:0`)),
        ],
        None,
        None,
      )
      equal(
        timelineFrame(current)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some(`${phase}/arena`),
      )
      equal(
        timelineFrame(current)
        ->Option.map(frame => frame.TimelineState.clocks)
        ->Option.mapOr(false, values => values->Array.some(({originMs}) => originMs == 5000.0)),
        true,
      )
      equal(
        timelineFrame(current)->Option.map(frame => frame.TimelineState.clocks),
        timelineFrame(EncounterScenario.at(frames, 1))->Option.map(
          frame => frame.TimelineState.clocks,
        ),
      )
    },
  )
)

check(
  "jeuno-first-walk",
  "waits for Prishe's charge cue and cancels the delayed warning on unseal",
  () => {
    let opening = [
      zone,
      Driver.wire(Input.log(2.0, 10.0, "SystemLogMessage 29:80000001:7DC:0:141E:F")),
      Driver.wire(Input.log(3.0, 100.0, Input.cast("9FE8", prishe, None, None))),
      Driver.wire(Input.tick(4.0, 4099.0)),
    ]
    equal(Driver.runEncounter(encounter, opening, None, None).session.alerts, [])
    partial(
      Driver.runEncounter(
        encounter,
        opening->Array.concat([Driver.wire(Input.tick(5.0, 4100.0))]),
        None,
        None,
      ).session.alerts,
      [{"messageKey": "prishe-knuckle-sandwich.smallCircle", "durationMs": 7700.0}],
    )
    let {session: current} = Driver.runEncounter(
      encounter,
      opening->Array.concat([
        Driver.wire(Input.log(5.0, 4100.0, "SystemLogMessage 29:80000001:7DE:0:141E:0")),
        Driver.wire(Input.tick(6.0, 6100.0)),
      ]),
      None,
      None,
    )
    equal(current.alerts, [])
    equal(running(current), Some(false))
  },
)

check(
  "jeuno-first-walk",
  "uses the Rage marker for its own cleave and clears it after the call",
  () => {
    let {frames} = Driver.runEncounter(
      encounter,
      [
        zone,
        player,
        Driver.wire(
          Input.log(3.0, 10.0, "TargetIcon 1B:10000001:Player:0000:0000:01D7:0000:0000:0000"),
        ),
        Driver.wire(Input.log(4.0, 20.0, Input.cast("9F67", shadow, None, None))),
        Driver.wire(Input.tick(5.0, 520.0)),
        Driver.wire(Input.log(6.0, 1000.0, Input.cast("9F67", shadow, None, None))),
        Driver.wire(Input.tick(7.0, 1500.0)),
      ],
      None,
      None,
    )
    equal(
      frames->Array.flatMap(({alerts}) => alerts)->Array.map(({messageKey}) => messageKey),
      ["global.tankCleaveOnYou", "shadow-lord-unbridled-rage-call.avoidCleave"],
    )
  },
)

check(
  "jeuno-first-walk",
  "collects simultaneous burning casts before calling the safe area and clears consumed flags",
  () => {
    let {frames} = Driver.runEncounter(
      encounter,
      [
        zone,
        Driver.wire(Input.log(2.0, 10.0, Input.cast("9F4D", shadow, None, None))),
        Driver.wire(Input.log(3.0, 100.0, Input.cast("9F4E", shadow, None, None))),
        Driver.wire(Input.tick(4.0, 210.0)),
        Driver.wire(Input.log(5.0, 1500.0, Input.cast("9F4D", shadow, None, None))),
        Driver.wire(Input.tick(6.0, 1700.0)),
      ],
      None,
      None,
    )
    equal(
      frames->Array.flatMap(({alerts}) => alerts)->Array.map(({messageKey}) => messageKey),
      ["shadow-lord-burning-moat.moatWithKeep", "shadow-lord-burning-moat.getInCircles"],
    )
  },
)

check("jeuno-first-walk", "resets the repeated knockback state between arena attempts", () => {
  let {frames} = Driver.runEncounter(
    encounter,
    [
      zone,
      Driver.wire(Input.log(2.0, 10.0, "SystemLogMessage 29:80000001:7DC:0:1418:F")),
      Driver.wire(Input.log(3.0, 100.0, Input.cast("9F50", shadow, None, None))),
      Driver.wire(Input.log(4.0, 200.0, Input.cast("9F50", shadow, None, None))),
      Driver.wire(Input.log(5.0, 300.0, "SystemLogMessage 29:80000001:7DE:0:1418:0")),
      Driver.wire(Input.log(6.0, 400.0, "SystemLogMessage 29:80000001:7DC:0:1418:F")),
      Driver.wire(Input.log(7.0, 500.0, Input.cast("9F50", shadow, None, None))),
    ],
    None,
    None,
  )
  equal(
    frames->Array.flatMap(({alerts}) => alerts)->Array.map(({messageKey}) => messageKey),
    [
      "shadow-lord-dark-nebula.lineSingleKnockback",
      "shadow-lord-dark-nebula.lineMultiKnockback",
      "shadow-lord-dark-nebula.lineSingleKnockback",
    ],
  )
})

["A23C", "9F51", "A0B9", "A177"]->Array.forEach(ability =>
  checkAsync(
    "jeuno-first-walk",
    `recovers repeated Nebula from ${ability} without observing its first cast`,
    async () => {
      let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
      [
        ("en", "Shadow Lord", "4x knockback from lines"),
        ("ko", "어둠의 왕", "4연속 선에서 넉백"),
      ]->Array.forEach(
        ((language, name, text)) => {
          let source: Input.actor = {...shadow, name}
          let run = Driver.runEncounter(encounter, [zone], Some("jeuno"), None)
          equal(run.log(100.0, Input.action(ability, source, None)).alerts, [])
          let current = run.log(200.0, Input.cast("9F50", source, None, None))
          partial(
            current.alerts,
            [
              {
                "messageKey": "shadow-lord-dark-nebula.lineMultiKnockback",
                "dueMs": 200.0,
                "durationMs": 3000.0,
                "severity": "alert",
              },
            ],
          )
          equal(
            translatedMessage(
              i18n,
              current.alerts
              ->Array.get(0)
              ->Option.map(alert => alert.SessionFrame.messageKey)
              ->Option.getOr(""),
              Some({language: language}),
            ),
            Some(text),
          )
          run.log(300.0, "Director 21:80000001:4000000F:4E0:00:00:00")->ignore
          partial(
            run.log(400.0, Input.cast("9F50", source, None, None)).alerts,
            [{"messageKey": "shadow-lord-dark-nebula.lineSingleKnockback"}],
          )
          equal(run.failures, [])
        },
      )
    },
  )
)

check("jeuno-first-walk", "does not infer Shadow Lord progress from another actor's action", () => {
  let run = Driver.runEncounter(encounter, [zone], None, None)
  run.log(100.0, Input.action("A0B9", prishe, None))->ignore
  partial(
    run.log(200.0, Input.cast("9F50", shadow, None, None)).alerts,
    [{"messageKey": "shadow-lord-dark-nebula.lineSingleKnockback"}],
  )
})

let fafnir: Input.actor = {id: "40000003", name: "Fafnir The Forgotten"}
let withHeading = (row, heading) => {
  let fields = row->String.split("|")
  fields->Array.setUnsafe(43, heading)
  fields->Array.join("|")
}
let breath = heading => withHeading(Input.action("9F6E", fafnir, None), heading)
let touchdown = () => Input.cast("A09C", fafnir, None, None)

[
  (Driver.text(Math.Constants.pi), "N"),
  ("0", "S"),
  (Driver.text(-.Math.Constants.pi /. 2.0), "W"),
]->Array.forEach(((heading, direction)) =>
  check(
    "jeuno-first-walk",
    `uses Fafnir's action heading ${heading} rather than his earlier cast heading`,
    () => {
      let {session: current} = Driver.runEncounter(
        encounter,
        [
          zone,
          Driver.wire(Input.log(2.0, 10.0, Input.cast("9F6E", fafnir, None, None))),
          Driver.wire(Input.log(3.0, 20.0, breath(heading))),
          Driver.wire(Input.log(4.0, 30.0, touchdown())),
        ],
        None,
        None,
      )
      partial(
        current.alerts,
        [{"messageKey": "fafnir-touchdown.outAtDirection", "values": {"safeDir": direction}}],
      )
    },
  )
)

check(
  "jeuno-first-walk",
  "a later breath cannot reuse an older direction when its heading is missing",
  () => {
    let run = Driver.runEncounter(encounter, [zone], None, None)
    run.log(10.0, breath("0"))->ignore
    run.log(20.0, breath(""))->ignore
    partial(run.log(30.0, touchdown()).alerts, [{"messageKey": "global.getOut"}])
  },
)

check("jeuno-first-walk", "keeps the first measured breath heading until Touchdown", () => {
  let run = Driver.runEncounter(encounter, [zone], None, None)
  let (first, late) = Input.twoTargetRows("9F6E", fafnir, "1020")
  run.log(10.0, withHeading(first, "0"))->ignore
  run.log(20.0, withHeading(late, ""))->ignore
  partial(
    run.log(30.0, touchdown()).alerts,
    [{"messageKey": "fafnir-touchdown.outAtDirection", "values": {"safeDir": "S"}}],
  )
})

check(
  "jeuno-first-walk",
  "fills a missing heading from the same execution for one Touchdown",
  () => {
    let run = Driver.runEncounter(encounter, [zone], None, None)
    let (first, late) = Input.twoTargetRows("9F6E", fafnir, "1022")
    run.log(10.0, withHeading(first, ""))->ignore
    run.log(20.0, withHeading(late, "0"))->ignore
    partial(
      run.log(30.0, touchdown()).alerts,
      [{"messageKey": "fafnir-touchdown.outAtDirection", "values": {"safeDir": "S"}}],
    )
    partial(run.log(20000.0, touchdown()).alerts, [{"messageKey": "global.getOut"}])
  },
)

check("jeuno-first-walk", "orphaned Sharp Spikes retire old headings", () => {
  let run = Driver.runEncounter(encounter, [zone], None, None)
  let (first, late) = Input.twoTargetRows("9F6E", fafnir, "1021")
  run.log(10.0, withHeading(first, "0"))->ignore
  run.log(10000.0, Input.action("9F97", fafnir, None))->ignore
  run.log(10100.0, withHeading(late, "0"))->ignore
  partial(run.log(12000.0, touchdown()).alerts, [{"messageKey": "global.getOut"}])
})

check("jeuno-first-walk", "a new breath cast retires the previous heading", () => {
  let run = Driver.runEncounter(encounter, [zone], None, None)
  run.log(20000.0, breath("0"))->ignore
  run.log(30000.0, Input.cast("9F6E", fafnir, None, None))->ignore
  partial(run.log(40000.0, touchdown()).alerts, [{"messageKey": "global.getOut"}])
})

[
  ("Fafnir The Forgotten", "0156", "9F97", "fafnir-sharp-spike-call.avoidCleave"),
  ("Ark Angel MR", "01D0", "A076", "angels-cloudsplitter-call.avoidCleave"),
  ("Shadow Lord", "01D7", "9F67", "shadow-lord-unbridled-rage-call.avoidCleave"),
]->Array.forEach(((name, marker, ability, avoid)) => {
  let boss: Input.actor = {id: "40000001", name}
  let cast = Input.cast(ability, boss, None, None)
  let mark = `TargetIcon 1B:10000001:Player:0000:0000:${marker}:0000:0000:0000`
  let start = () => {
    let run = createDriver(registration, "jeuno-first-walk", None, None)
    run.next(zone)->ignore
    run.next(player)->ignore
    run
  }
  check("jeuno-first-walk", `discards orphaned ${name} markers on resolution`, () => {
    let run = start()
    run.log(100.0, mark)->ignore
    let resolution = Input.action(ability, boss, None)
    run.log(6000.0, resolution)->ignore
    run.log(20000.0, cast)->ignore
    partial(run.tick(20500.0).alerts, [{"messageKey": avoid}])
    run.log(30000.0, mark)->ignore
    run.log(30010.0, resolution)->ignore
    run.log(30100.0, cast)->ignore
    partial(run.tick(30600.0).alerts, [{"messageKey": "global.tankCleaveOnYou"}])
  })
  check("jeuno-first-walk", `keeps one deadline for overlapping ${name} casts`, () => {
    let run = start()
    run.log(100.0, cast)->ignore
    run.log(120.0, cast)->ignore
    run.log(200.0, mark)->ignore
    equal(run.tick(599.0).alerts, [])
    partial(run.tick(600.0).alerts, [{"messageKey": "global.tankCleaveOnYou"}])
    equal(run.tick(620.0).alerts, [])
  })
})

let clone: Input.actor = {id: "40000003", name: "Lordly Shadow"}
[
  (shadow, "9F44", "shadow-lord-implosion.rightAndOut", 0.0, 7000.0),
  (clone, "9F44", "lordly-shadow-implosion.rightAndOut", 3000.0, 7000.0),
  (prishe, "9FE8", "prishe-knuckle-sandwich.smallCircle", 4000.0, 7700.0),
  (prishe, "9FE9", "prishe-knuckle-sandwich.midCircle", 6000.0, 5700.0),
  (prishe, "9FF6", "prishe-auroral-uppercut.shortKnockback", 4000.0, 7700.0),
  (prishe, "9FF8", "prishe-auroral-uppercut.bigKnockback", 6000.0, 5700.0),
]->Array.forEach(((source, ability, messageKey, delay, durationMs)) =>
  check("jeuno-first-walk", `times ${messageKey} from the matched caster and charge`, () => {
    let run = Driver.runEncounter(encounter, [zone, player], None, None)
    let cast = run.log(100.0, Input.cast(ability, source, None, None))
    let dueMs = 100.0 +. delay
    let result = if delay == 0.0 {
      cast
    } else {
      equal(cast.alerts, [])
      equal(run.tick(dueMs -. 1.0).alerts, [])
      run.tick(dueMs)
    }
    partial(result.alerts, [{"messageKey": messageKey, "dueMs": dueMs, "durationMs": durationMs}])
  })
)
