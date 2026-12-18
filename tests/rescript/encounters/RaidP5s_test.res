open EncounterTimelineScenario
let registration = registration("ew-raid-p5s")
let boss: Input.actor = {id: "40000001", name: "Proto-Carbuncle"}
let targetX = LogLineDefinitions.fieldIndex("21", "targetX")
let targetY = LogLineDefinitions.fieldIndex("21", "targetY")
let enter = () => {
  let driver = createDriver(registration, "p5s", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "43A", "elapsedMs": 0.0}))->ignore
  driver
}
let stone = (x, y, ~row: Input.aim={actionSequence: "70000001"}, ()) => {
  let fields =
    Input.action("76FE", boss, Some({...row, actionSequence: "70000001"}))->String.split("|")
  fields->Array.setUnsafe(targetX, Driver.text(x))
  fields->Array.setUnsafe(targetY, Driver.text(y))
  fields->Array.join("|")
}
check("p5s", "waits 300ms and announces the Ruby Glow 1 quadrant from the stone targets", () => {
  let run = enter()
  run.log(29100.0, stone(92.5, 99.0, ()))->ignore
  run.log(29101.0, stone(107.5, 99.0, ()))->ignore
  run.log(29102.0, stone(107.5, 101.0, ()))->ignore
  equal(run.tick(29399.0).alerts, [])
  partial(
    run.tick(29400.0).alerts,
    [{"messageKey": "safeQuadrant", "severity": "info", "values": {"dir": "SW"}}],
  )
  equal(run.log(122700.0, stone(96.0, 96.0, ())).alerts, [])
  equal(run.tick(123000.0).alerts, [])
})

[false, true]->Array.forEach(omitted =>
  check(
    "p5s",
    `does not count poison as a Ruby Glow 1 magic stone, missing magic=${Driver.text(omitted)}`,
    () => {
      let run = enter()
      run.log(29100.0, stone(92.5, 99.0, ()))->ignore
      run.log(29101.0, stone(107.5, 99.0, ~row={targetIndex: 1.0, targetCount: 4.0}, ()))->ignore
      if !omitted {
        run.log(29102.0, stone(107.5, 101.0, ~row={targetIndex: 2.0, targetCount: 4.0}, ()))->ignore
      }
      run.log(29103.0, stone(96.0, 104.0, ~row={targetIndex: 3.0, targetCount: 4.0}, ()))->ignore
      partial(
        run.tick(29400.0).alerts,
        omitted ? [] : [{"messageKey": "safeCorner", "severity": "info", "values": {"dir": "SW"}}],
      )
    },
  )
)

[false, true]->Array.forEach(incomplete =>
  check(
    "p5s",
    `queries the observed stones and requires a complete Ruby Glow 3 route, partial=${Driver.text(
        incomplete,
      )}`,
    () => {
      let run = enter()
      let casts = [
        ("7703", [(92.0, 92.0), (108.0, 92.0)]),
        ("7704", [(92.0, 92.0), (92.0, 108.0)]),
        ("7705", [(92.0, 92.0), (108.0, 92.0), (92.0, 108.0)]),
        ("7706", [(108.0, 92.0), (92.0, 108.0), (108.0, 108.0)]),
      ]
      let positions =
        casts
        ->Array.mapWithIndex(
          ((spell, quadrants), wave) =>
            quadrants->Array.mapWithIndex(
              ((x, y), ordinal): PositionQueryFields.sample => {
                let index = Int.toFloat(ordinal)
                let wave = Int.toFloat(wave)
                let actorId = hex(1073741840.0 +. wave *. 4.0 +. index)->String.toUpperCase
                run.log(
                  164000.0 +. wave *. 100.0 +. index,
                  Input.cast(spell, {...boss, id: actorId}, None, None),
                )->ignore
                {actorId, x, y, sampledAtMs: 165710.0}
              },
            ),
        )
        ->Array.flat
      let request = run.request(Some(run.log(165700.0, Input.action("7702", boss, None))))
      partial(request, {"actorIds": positions->Array.map(({actorId}) => actorId)})
      let alerts = run.reply(
        165720.0,
        request,
        PositionQuery.Positions({
          positions: incomplete ? positions->Array.slice(~start=0, ~end=-1) : positions,
        }),
      ).alerts
      let expected = incomplete
        ? []
        : [
            {
              "messageKey": "topazRoute",
              "durationMs": 12000.0,
              "values": {"first": "SE", "second": "SE", "third": "SE", "fourth": "NW"},
            },
          ]
      partial(alerts, expected)
    },
  )
)

check("p5s", "counts Claw to Tail hits once across Ability rows", () => {
  let run = enter()
  run.log(228000.0, Input.cast("770E", boss, None, None))->ignore
  [0.0, 1.0, 2.0, 3.0, 4.0]->Array.forEach(n => {
    let actionSequence = hex(1879048192.0 +. n)
    equal(
      run.log(
        233000.0 +. n *. 100.0,
        Input.action("7710", boss, Some({actionSequence: actionSequence})),
      ).alerts,
      [],
    )
    equal(
      run.log(
        233001.0 +. n *. 100.0,
        Input.action("7710", boss, Some({actionSequence, targetIndex: 1.0, targetCount: 2.0})),
      ).alerts,
      [],
    )
  })
  partial(
    run.log(
      233500.0,
      Input.action("7710", boss, Some({targetIndex: 1.0, targetCount: 2.0})),
    ).alerts,
    [{"messageKey": "moveFront", "severity": "info"}],
  )
})

check("p5s", "warns once per Raging Tail even when target rows interleave", () => {
  let run = enter()
  partial(
    run.log(236700.0, Input.action("7A0C", boss, Some({actionSequence: "1A"}))).alerts,
    [{"messageKey": "moveBehind", "severity": "info"}],
  )
  partial(
    run.log(
      414900.0,
      Input.action("7A0C", boss, Some({actionSequence: "1B", targetIndex: 1.0, targetCount: 8.0})),
    ).alerts,
    [{"messageKey": "moveBehind", "severity": "info"}],
  )
  equal(
    run.log(
      414901.0,
      Input.action(
        "7A0C",
        boss,
        Some({actionSequence: "001a", targetIndex: 1.0, targetCount: 8.0}),
      ),
    ).alerts,
    [],
  )
})

check("p5s", "does not bring an old Raging Claw target row into the next six-hit count", () => {
  let run = enter()
  run.log(228000.0, Input.cast("770E", boss, None, None))->ignore
  run.log(233000.0, Input.action("7710", boss, Some({actionSequence: "1A"})))->ignore
  run.log(398000.0, Input.cast("770E", boss, None, None))->ignore
  run.log(
    405000.0,
    Input.action("7710", boss, Some({actionSequence: "001a", targetIndex: 1.0, targetCount: 8.0})),
  )->ignore
  [405100.0, 405200.0, 405300.0, 405400.0, 405500.0]->Array.forEach(at => {
    equal(run.log(at, Input.action("7710", boss, None)).alerts, [])
  })
  partial(
    run.log(405600.0, Input.action("7710", boss, None)).alerts,
    [{"messageKey": "moveFront", "severity": "info"}],
  )
})
