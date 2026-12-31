open EncounterTimelineScenario
let entry = registration("dt-raid-r8s")
let registration = entry
let boss: Input.actor = {id: "40000001", name: "Howling Blade"}
let player: Input.actor = {id: "10FF0001", name: "Player"}
let pack = () => {
  let run = createDriver(registration, "r8s-pack", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4EF"}))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": 24.0,
    }),
  )->ignore
  run.log(100.0, Input.cast("A3C8", boss, None, None))->ignore
  run.log(200.0, Input.gain("1127", boss, player, Some("00"), Some(21.0)))->ignore
  run.log(300.0, "TargetIcon 1B:10FF0002:Other:0000:0000:0017:0000:0000:0000")->ignore
  run.log(400.0, "TargetIcon 1B:10FF0003:Another:0000:0000:0017:0000:0000:0000")->ignore
  run
}
[(0.96, 1960.0, "info"), (3.96, 4960.0, "alarm")]->Array.forEach(((duration, dueMs, severity)) =>
  check("r8s-pack", `keeps the ${Driver.text(duration)}-second Pack reminder at expiry`, () => {
    let run = pack()
    run.log(1000.0, Input.gain("B7D", boss, player, Some("00"), Some(duration)))->ignore
    // Both applications have one millisecond left here. Only the long one counted a surge.
    let before = run.tick(dueMs -. 1.0)
    equal(before.alerts, [])
    partial(before.sharedState, {"surges": severity == "alarm" ? 1 : 0})
    partial(
      run.tick(dueMs).alerts,
      [
        {
          "messageKey": "packElement",
          "dueMs": dueMs,
          "severity": severity,
          "values": {"element": "Stone", "number": 1.0},
        },
      ],
    )
  })
)

[
  Input.cast("A3CB", boss, None, None),
  Input.cast("A3C8", boss, None, None),
  Input.action("A82D", boss, None),
  "Director 21:80034E6C:4000000F:4EF:00:00:00",
]->Array.forEach(boundary =>
  check("r8s-pack", `cancels both Pack reminders at boundary ${boundary}`, () => {
    let run = pack()
    run.log(1000.0, Input.gain("B7D", boss, player, Some("00"), Some(0.96)))->ignore
    run.log(1100.0, Input.gain("B7D", boss, player, Some("00"), Some(3.96)))->ignore
    run.log(1200.0, boundary)->ignore
    equal(run.tick(1960.0).alerts, [])
    equal(run.tick(5060.0).alerts, [])
    equal(run.failures, [])
  })
)

check("r8s-pack", "clears old assignments and restarts Pack's group counters", () => {
  let run = pack()
  run.log(1000.0, Input.gain("B7D", boss, player, Some("00"), Some(3.96)))->ignore
  run.log(1200.0, Input.cast("A3C8", boss, None, None))->ignore
  partial(
    run.session.sharedState,
    {"group": 0.0, "element": Null.null, "predation": 0.0, "surges": 0.0, "firstTarget": Null.null},
  )
  run.log(1300.0, Input.gain("1128", boss, player, Some("00"), Some(21.0)))->ignore
  run.log(1400.0, "TargetIcon 1B:10FF0002:Other:0000:0000:0017:0000:0000:0000")->ignore
  run.log(1500.0, "TargetIcon 1B:10FF0003:Another:0000:0000:0017:0000:0000:0000")->ignore
  run.log(2100.0, Input.gain("B7D", boss, player, Some("00"), Some(3.96)))->ignore
  equal(run.tick(4960.0).alerts, [])
  partial(
    run.tick(6060.0).alerts,
    [
      {
        "messageKey": "packElement",
        "dueMs": 6060.0,
        "severity": "alarm",
        "values": {"element": "Wind", "number": 1.0},
      },
    ],
  )
})

check("r8s-pack", "separates Predation and Purge pairs even though they share marker 0017", () => {
  let run = pack()
  let first = "TargetIcon 1B:10FF0002:Other:0000:0000:0017:0000:0000:0000"
  let second = "TargetIcon 1B:10FF0003:Another:0000:0000:0017:0000:0000:0000"
  equal(run.log(500.0, first).alerts, [])
  partial(
    run.log(600.0, second).alerts,
    [{"messageKey": "predation", "values": {"first": "Other", "second": "Another"}}],
  )
  partial(run.session.sharedState, {"predation": 2.0})
  equal(run.log(700.0, first).alerts, [])
  run.log(2000.0, Input.action("A82D", boss, None))->ignore
  equal(run.log(2100.0, second).alerts, [])
  partial(
    run.log(2200.0, first).alerts,
    [{"messageKey": "purge", "values": {"first": "Another", "second": "Other"}}],
  )
  partial(run.session.sharedState, {"predation": 2.0})
  equal(run.log(2300.0, first).alerts, [])
  run.log(3500.0, Input.cast("A477", boss, None, None))->ignore
  equal(run.log(3600.0, first).alerts, [])
  run.log(4700.0, Input.action("A45A", boss, None))->ignore
  partial(
    run.log(4800.0, second).alerts,
    [{"messageKey": "purge", "values": {"first": "Other", "second": "Another"}}],
  )
})

check("r8s-pack", "counts one long surge per second and ignores short pops", () => {
  let run = pack()
  let long = Input.gain("B7D", boss, player, Some("00"), Some(3.96))
  run.log(1000.0, Input.gain("B7D", boss, player, Some("00"), Some(0.96)))->ignore
  partial(run.session.sharedState, {"surges": 0})
  run.log(2000.0, long)->ignore
  run.log(2999.0, long)->ignore
  partial(run.session.sharedState, {"surges": 1})
  partial(run.log(3000.0, long).sharedState, {"surges": 2})
})
