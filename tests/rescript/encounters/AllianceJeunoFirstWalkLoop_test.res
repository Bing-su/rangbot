open EncounterTimelineScenario
let registration = registration("dt-alliance-jeuno-first-walk")
let scenarios = [
  {
    "boss": "fafnir",
    "place": "141F",
    "source": "Fafnir the Forgotten",
    "ability": "9F91",
    "boundary": 441000.0,
    "late": 30000.0,
    "next": "center-202718",
    "remainingMs": 3100.0,
  },
  {
    "boss": "ark-angels",
    "place": "1420",
    "source": "Ark Angel MR",
    "ability": "A06A",
    "boundary": 577600.0,
    "late": 2500.0,
    "next": "rampage-x4-line-indicators-303301",
    "remainingMs": 4400.0,
  },
  {
    "boss": "shadow-lord",
    "place": "1418",
    "source": "Shadow Lord",
    "ability": "9F6A",
    "boundary": 564100.0,
    "late": 2500.0,
    "next": "shadow-spawn-402610",
    "remainingMs": 4300.0,
  },
]
scenarios->Array.forEach(scenario => {
  [0.0, 1.0]->Array.forEach(offset =>
    check(
      "jeuno-first-walk-loop",
      `ignores correction ${scenario["boss"]} at the window end plus ${Driver.text(offset)} ms`,
      () => {
        let run = createDriver(registration, "jeuno-loop-expired", None, None)
        run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4E0"}))->ignore
        run.log(
          0.0,
          `SystemLogMessage 29:80000001:7DC:0:${Driver.text(scenario["place"])}:0`,
        )->ignore
        let atMs = scenario["boundary"] +. scenario["late"] +. offset
        run.tick(atMs)->ignore
        let before = run.upcoming()
        run.log(
          atMs,
          Input.action(scenario["ability"], {id: "40000001", name: scenario["source"]}, None),
        )->ignore
        equal(run.upcoming(), before)
        equal(run.failures, [])
      },
    )
  )

  [-1000.0, 0.0, 1000.0, scenario["late"] -. 1.0]->Array.forEach(offset =>
    check(
      "jeuno-first-walk-loop",
      `corrects the repeated schedule ${scenario["boss"]} at boundary ${Driver.text(offset)} ms`,
      () => {
        let run = createDriver(registration, "jeuno-loop", None, None)
        run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4E0"}))->ignore
        run.log(
          0.0,
          `SystemLogMessage 29:80000001:7DC:0:${Driver.text(scenario["place"])}:0`,
        )->ignore
        run.tick(min(scenario["boundary"], scenario["boundary"] +. offset) -. 1.0)->ignore
        run.log(
          scenario["boundary"] +. offset,
          Input.action(scenario["ability"], {id: "40000001", name: scenario["source"]}, None),
        )->ignore
        equal(
          timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
          Some(`${Driver.text(scenario["boss"])}/rotation`),
        )
        equal(remaining(run, `/${Driver.text(scenario["next"])}`), Some(scenario["remainingMs"]))
        equal(run.failures, [])
      },
    )
  )
})
