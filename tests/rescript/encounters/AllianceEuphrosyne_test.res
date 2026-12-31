open EncounterTimelineScenario
@module("$project/src/content/encounters/06-ew/alliance/euphrosyne/timeline.kdl?raw")
external timeline: string = "default"
let nophica: Input.actor = {id: "40000001", name: "Nophica"}
let althyk: Input.actor = {id: "40000002", name: "Althyk"}
let nymeia: Input.actor = {id: "40000003", name: "Nymeia"}
let halone: Input.actor = {id: "40000004", name: "Halone"}
let menphina: Input.actor = {id: "40000005", name: "Menphina"}
let me: Input.actor = {id: "10000001", name: "Player"}
let entry = registration("ew-alliance-euphrosyne")
let pull = () => {
  let run = createDriver(entry, "euphrosyne", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "45E", "elapsedMs": 0.0}))->ignore
  run.log(1.0, `ChangePrimaryPlayer 02:${Driver.text(me.id)}:${Driver.text(me.name)}`)->ignore
  run
}
let observeHydrostasis = (run: Driver.driver, startMs, initial) => {
  run.log(startMs, Input.action("7A3A", nymeia, None))->ignore
  let rows =
    [
      {"abilityId": "7A3B", "actor": "40000006", "castSeconds": 16.0, "x": 50.0, "y": -751.0},
      {"abilityId": "7A3C", "actor": "40000007", "castSeconds": 19.0, "x": 40.0, "y": -730.0},
    ]->Array.concat(
      initial
        ? [{"abilityId": "7A3D", "actor": "40000008", "castSeconds": 22.0, "x": 60.0, "y": -730.0}]
        : [],
    )
  rows->Array.forEach(row => {
    let abilityId = row["abilityId"]
    let actor = row["actor"]
    let castSeconds = row["castSeconds"]
    run.log(
      startMs +. 1100.0,
      Input.cast(
        abilityId,
        {id: actor, name: nymeia.name},
        None,
        Some({castTimeSeconds: castSeconds}),
      ),
    )->ignore
  })
  rows->Array.forEach(row => {
    let actor = row["actor"]
    let x = row["x"]
    let y = row["y"]
    run.log(
      startMs +. 1200.0,
      `271 10F:${Driver.text(actor)}:0:00:00:${Driver.text(x)}:${Driver.text(y)}:0`,
    )->ignore
  })
}
check(
  "euphrosyne",
  "anchors each arena independently and rebases Nophica's observed repeat",
  () => {
    let idle = createTimeline(readDocument(timeline))
    let opening = TimelineReplay.advance(
      idle,
      100.0,
      Some("SystemLogMessage"),
      Some(dict{"id": "7DC", "param1": "10A9"}),
    )
    equal(opening.TimelineState.phaseId, Some("nophica/main"))
    let repeat = TimelineReplay.advance(
      opening,
      322400.0,
      Some("Ability"),
      Some(dict{"id": "7C08", "source": "Nophica"}),
    )
    contains(
      TimelineRuntime.project(repeat, {horizonMs: 12000.0, maxRows: 12.0}).rows,
      someObject({"eventId": "nophica/main/floral-haze-11794", "remainingMs": 9100.0}),
    )
    let next = TimelineReplay.advance(
      repeat,
      410000.0,
      Some("SystemLogMessage"),
      Some(dict{"id": "7DC", "param1": "10AB"}),
    )
    equal(next.TimelineState.phaseId, Some("althyk-and-nymeia/main"))
    contains(
      TimelineRuntime.project(next, {horizonMs: 16000.0, maxRows: 6.0}).rows,
      someObject({
        "eventId": "althyk-and-nymeia/main/spinner-s-wheel-20135",
        "remainingMs": 13500.0,
      }),
    )
  },
)

check("euphrosyne", "uses Floral Haze only in the last ten seconds of the local debuff", () => {
  let run = pull()
  run.log(1000.0, Input.gain("DD4", nophica, me, Some("00"), Some(16.0)))->ignore
  partial(
    run.log(6999.0, Input.cast("801A", nophica, None, None)).alerts,
    [{"messageKey": "global.getOut"}],
  )
  partial(
    run.log(7000.0, Input.cast("801A", nophica, None, None)).alerts,
    [{"messageKey": "marchLeftOut"}],
  )
  partial(
    run.log(17000.0, Input.cast("8018", nophica, None, None)).alerts,
    [{"messageKey": "global.getIn"}],
  )
})

check("euphrosyne", "speaks the accelerated Spinner warning once at the tether deadline", () => {
  let run = pull()
  partial(
    run.log(2000.0, Input.gain("D3B", nymeia, me, Some("00"), Some(20.0))).alerts,
    [{"messageKey": "stopSoon", "severity": "info"}],
  )
  let spinner = () => {
    let key = RuleTask.stateKey(
      "spinner-window",
      run.session.mechanicOwner->Option.getOrThrow,
      None,
    )
    (InstanceStore.get(run.session.logRuleState, key)->Option.getOrThrow).localState
  }
  let pending = spinner()
  partial(pending, {"effectId": "D3B", "targetId": me.id, "sourceId": nymeia.id})
  run.log(
    3000.0,
    `Tether 23:${Driver.text(me.id)}:${Driver.text(me.name)}:${Driver.text(
        althyk.id,
      )}:${Driver.text(althyk.name)}:0000:0000:00DF:0:0:0`,
  )->ignore
  equal(run.tick(14499.0).alerts, [])
  equal(spinner(), pending)
  partial(run.tick(14500.0).alerts, [{"messageKey": "global.stopEverything"}])
  equal(spinner(), Replay.raw(None))
  equal(run.tick(20000.0).alerts, [])
})

check(
  "euphrosyne",
  "keeps the initial and repeated Hydrostasis cue timing in a continuous pull",
  () => {
    let run = pull()
    observeHydrostasis(run, 144100.0, true)->ignore
    equal(run.tick(146699.0).alerts, [])
    partial(
      run.tick(146700.0).alerts,
      [{"messageKey": "hydrostasis", "values": {"first": "N", "second": "SW", "third": "SE"}}],
    )
    observeHydrostasis(run, 247700.0, false)->ignore
    equal(run.tick(250299.0).alerts, [])
    partial(
      run.tick(250300.0).alerts,
      [{"messageKey": "hydrostasis", "values": {"first": "SE", "second": "N", "third": "SW"}}],
    )
    equal(run.log(259800.0, Input.cast("7A3E", nymeia, None, None)).alerts, [])
  },
)

check(
  "euphrosyne",
  "waits for the accelerated cast when the two observed Hydrostasis casters are ambiguous",
  () => {
    let run = pull()
    observeHydrostasis(run, 247700.0, false)->ignore
    equal(run.tick(250300.0).alerts, [])
    partial(
      run.log(259800.0, Input.cast("7A3E", nymeia, None, None)).alerts,
      [{"messageKey": "hydrostasis", "values": {"first": "SE", "second": "N", "third": "SW"}}],
    )
  },
)

check(
  "euphrosyne",
  "uses the surviving initial third knockback to identify the first observed repeat",
  () => {
    let run = pull()
    run.log(167200.0, Input.action("7A3D", nymeia, None))->ignore
    observeHydrostasis(run, 247700.0, false)->ignore
    partial(
      run.tick(250300.0).alerts,
      [{"messageKey": "hydrostasis", "values": {"first": "SE", "second": "N", "third": "SW"}}],
    )
  },
)

check("euphrosyne", "drops an incomplete initial sequence before the next Hydrostasis", () => {
  let run = pull()
  observeHydrostasis(run, 144100.0, false)->ignore
  equal(run.tick(146700.0).alerts, [])
  run.log(247700.0, Input.action("7A3A", nymeia, None))->ignore
  equal(run.log(259800.0, Input.cast("7A3E", nymeia, None, None)).alerts, [])
})

check(
  "euphrosyne",
  "expires an unconfirmed route when only the next accelerated cast survives",
  () => {
    let run = pull()
    observeHydrostasis(run, 144100.0, false)->ignore
    equal(run.tick(146700.0).alerts, [])
    equal(run.log(259800.0, Input.cast("7A3E", nymeia, None, None)).alerts, [])
    observeHydrostasis(run, 401600.0, false)->ignore
    partial(
      run.tick(404200.0).alerts,
      [{"messageKey": "hydrostasis", "values": {"first": "SE", "second": "N", "third": "SW"}}],
    )
    equal(run.log(413600.0, Input.cast("7A3E", nymeia, None, None)).alerts, [])
  },
)

check(
  "euphrosyne",
  "previews the complete Tetrapagos route then advances on each distinct hit",
  () => {
    let run = pull()
    run.log(1000.0, Input.cast("7D45", halone, None, None))->ignore
    [("7D46", 2000.0), ("7D49", 3000.0), ("7D47", 4000.0)]->Array.forEach(((id, time)) => {
      run.log(time, Input.cast(id, halone, None, None))->ignore
    })
    partial(
      run.log(5000.0, Input.cast("7D48", halone, None, None)).alerts,
      [
        {
          "messageKey": "tetraRoute",
          "values": {"first": "Out", "second": "Right", "third": "In", "fourth": "Left"},
        },
      ],
    )
    let actionSequence = "3242"
    partial(
      run.log(6000.0, Input.action("7D4B", halone, Some({actionSequence: actionSequence}))).alerts,
      [{"messageKey": "tetra.Right", "durationMs": 1500.0}],
    )
    equal(
      run.log(
        6010.0,
        Input.action("7D4B", halone, Some({actionSequence, targetIndex: 2.0, targetCount: 4.0})),
      ).alerts,
      [],
    )
    partial(
      run.log(7500.0, Input.action("7D4D", halone, None)).alerts,
      [{"messageKey": "tetra.In"}],
    )
  },
)

check(
  "euphrosyne",
  "pairs attached Frost with the observed Claw and clears evidence before the next cast",
  () => {
    let run = pull()
    run.log(1000.0, Input.cast("7BD7", menphina, None, None))->ignore
    run.log(1100.0, Input.cast("7BE0", menphina, None, None))->ignore
    equal(run.tick(1299.0).alerts, [])
    partial(run.tick(1300.0).alerts, [{"messageKey": "frostBackLeft"}])
    run.log(8000.0, Input.cast("7BD7", menphina, None, None))->ignore
    equal(run.tick(8300.0).alerts, [])
    run.log(12000.0, Input.cast("7BE1", menphina, None, None))->ignore
    run.log(12100.0, Input.cast("7BDA", menphina, None, None))->ignore
    partial(run.tick(12400.0).alerts, [{"messageKey": "frostFrontRight"}])
  },
)

check(
  "euphrosyne",
  "uses a surviving Tetrapagos effect to locate the next move after a missed earlier hit",
  () => {
    let run = pull()
    run.log(1000.0, Input.cast("7D45", halone, None, None))->ignore
    ["7D46", "7D49", "7D47", "7D48"]->Array.forEachWithIndex((id, index) =>
      run.log(2000.0 +. Int.toFloat(index) *. 100.0, Input.cast(id, halone, None, None))->ignore
    )
    partial(
      run.log(
        7500.0,
        Input.action("7D4D", halone, Some({targetIndex: 2.0, targetCount: 4.0})),
      ).alerts,
      [{"messageKey": "tetra.In"}],
    )
  },
)

[true, false]->Array.forEach(accelerated =>
  check(
    "euphrosyne",
    `cancels a removed Spinner at both deadlines (accelerated ${Bool.toString(accelerated)})`,
    () => {
      let run = pull()
      run.log(2000.0, Input.gain("D3B", nymeia, me, Some("00"), Some(20.0)))->ignore
      if accelerated {
        run.log(3000.0, "Tether 23:10000001:Player:40000002:Althyk:0000:0000:00DF:0:0:0")->ignore
      }
      run.log(
        4000.0,
        "StatusRemove 1E:D3B:Effect:0.00:40000003:Nymeia:10000001:Player:00:50000:50000",
      )->ignore
      equal(run.tick(14500.0).alerts, [])
      equal(run.tick(20000.0).alerts, [])
    },
  )
)

check(
  "euphrosyne",
  "keeps the normal Spinner deadline when another player loses the effect",
  () => {
    let run = pull()
    run.log(2000.0, Input.gain("D39", nymeia, me, Some("00"), Some(20.0)))->ignore
    run.log(
      4000.0,
      "StatusRemove 1E:D39:Effect:0.00:40000003:Nymeia:10000002:Other:00:50000:50000",
    )->ignore
    equal(run.tick(19999.0).alerts, [])
    partial(run.tick(20000.0).alerts, [{"messageKey": "lookAwayNymeia", "dueMs": 20000.0}])
  },
)

[(nophica, "7C23"), (halone, "7D78")]->Array.forEach(((source, id)) =>
  check("euphrosyne", "a late personal " ++ id ++ " cannot silence the next group warning", () => {
    let run = pull()
    let other = Input.cast(id, source, Some(althyk), None)
    let personal = Input.cast(id, source, Some(me), None)
    run.log(100.0, other)->ignore
    partial(run.tick(400.0).alerts, [{"messageKey": "tankBusters"}])
    partial(run.log(401.0, personal).alerts, [{"messageKey": "global.tankBusterOnYou"}])
    run.log(5100.0, other)->ignore
    partial(run.tick(5400.0).alerts, [{"messageKey": "tankBusters"}])
    partial(run.log(10100.0, personal).alerts, [{"messageKey": "global.tankBusterOnYou"}])
    equal(run.tick(10400.0).alerts, [])
  })
)

check("euphrosyne", "Lunar Kiss keeps late personal advice separate from the next laser", () => {
  let run = pull()
  let other = "TargetIcon 1B:10000002:Other:0000:0000:019C:0000:0000:0000"
  let self = "TargetIcon 1B:10000001:Player:0000:0000:019C:0000:0000:0000"
  run.log(100.0, other)->ignore
  partial(run.tick(400.0).alerts, [{"messageKey": "avoidTankLaser"}])
  partial(run.log(401.0, self).alerts, [{"messageKey": "tankLaserOnYou"}])
  run.log(5100.0, other)->ignore
  partial(run.tick(5400.0).alerts, [{"messageKey": "avoidTankLaser"}])
  run.log(10100.0, other)->ignore
  partial(run.log(10400.0, self).alerts, [{"messageKey": "tankLaserOnYou"}])
  equal(run.tick(10400.0).alerts, [])
})
