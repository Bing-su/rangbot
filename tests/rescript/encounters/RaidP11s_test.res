open EncounterTimelineScenario
let boss: Input.actor = {id: "40000001", name: "Themis"}
let darkAdd: Input.actor = {id: "40000002", name: "Illusory Themis"}
let lightAdd: Input.actor = {id: "40000003", name: "Illusory Themis"}
let player: Input.actor = {id: "10000001", name: "Player"}
let buddy: Input.actor = {id: "10000002", name: "Buddy"}
let alpha: Input.actor = {id: "10000003", name: "Alpha"}
let beta: Input.actor = {id: "10000004", name: "Beta"}
let registered = registration("ew-raid-p11s")
let pull = () => {
  let run = createDriver(registered, "p11s", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "480", "elapsedMs": 0.0}))->ignore
  run.log(
    1.0,
    `ChangePrimaryPlayer 02:${Driver.text(player.id)}:${Driver.text(player.name)}`,
  )->ignore
  run
}
let tether = (id, source: Input.actor, target: Input.actor) => {
  `Tether 23:${Driver.text(source.id)}:${Driver.text(source.name)}:${Driver.text(
      target.id,
    )}:${Driver.text(target.name)}:0000:0000:${id}:0000:0000:0000`
}
let marker = (id, targetId, target) => {
  `TargetIcon 1B:${targetId}:${target}:0000:0000:${id}:0000:0000:0000`
}
[true, false]->Array.forEach(hasLightTether =>
  check(
    "p11s",
    `uses the dark tether at the 5.7s ruling, light tether present=${Driver.text(hasLightTether)}`,
    () => {
      let run = pull()
      run.log(90000.0, Input.cast("8219", boss, None, None))->ignore
      run.log(93000.0, tether("00F9", darkAdd, player))->ignore
      if hasLightTether {
        run.log(93100.0, tether("00F9", lightAdd, buddy))->ignore
      }
      equal(run.log(95000.0, Input.cast("87D1", darkAdd, None, None)).alerts, [])
      equal(run.tick(100699.0).alerts, [])
      partial(run.tick(100700.0).alerts, [{"messageKey": "tankTether", "severity": "alarm"}])
      run.log(200000.0, Input.cast("81FE", boss, None, None))->ignore
      partial(
        run.log(201000.0, Input.cast("87D1", darkAdd, None, None)).alerts,
        [{"messageKey": "partyStack", "severity": "alert"}],
      )
    },
  )
)

check(
  "p11s",
  "collects both near pairs before warning for the local Dark and Light assignment",
  () => {
    let run = pull()
    run.log(210000.0, Input.cast("81FE", boss, None, None))->ignore
    run.log(211000.0, Input.gain("DE3", boss, player, None, None))->ignore
    run.log(211100.0, tether("00F0", buddy, player))->ignore
    run.log(211200.0, tether("00F1", alpha, beta))->ignore
    equal(run.tick(211599.0).alerts, [])
    partial(
      run.tick(211600.0).alerts,
      [
        Replay.raw({"messageKey": "lightNear", "values": {"player": "Buddy", "role": "unknown"}}),
        Replay.raw({"messageKey": "otherNear", "values": {"player1": "Alpha", "player2": "Beta"}}),
      ],
    )
    run.log(211700.0, tether("00F0", buddy, player))->ignore
    equal(run.tick(212200.0).alerts, [])
  },
)

check(
  "p11s",
  "orders Lightstream cylinders by actor ID after calibrating the marker offset",
  () => {
    let run = pull()
    run.log(100.0, marker("01FB", buddy.id, buddy.name))->ignore
    equal(run.log(15000.0, marker("00BD", "40000103", "Arcane Cylinder")).alerts, [])
    equal(run.log(15010.0, marker("00BC", "40000101", "Arcane Cylinder")).alerts, [])
    partial(
      run.log(15020.0, marker("00BC", "40000102", "Arcane Cylinder")).alerts,
      [{"messageKey": "global.direction.NW"}],
    )
  },
)

check("p11s", "clears an incomplete cylinder set when Lightstream resolves", () => {
  let run = pull()
  let cylinder: Input.actor = {id: "40000011", name: "Arcane Cylinder"}
  run.log(100.0, marker("01FB", player.id, player.name))->ignore
  run.log(225000.0, marker("00BC", cylinder.id, cylinder.name))->ignore
  run.log(225100.0, marker("00BC", "40000012", cylinder.name))->ignore
  run.log(
    233200.0,
    Input.action("8207", cylinder, Some({target: player, targetIndex: 1.0, targetCount: 2.0})),
  )->ignore
  equal(run.log(585000.0, marker("00BD", "40000015", cylinder.name)).alerts, [])
  equal(run.log(585100.0, marker("00BD", "40000013", cylinder.name)).alerts, [])
  partial(
    run.log(585200.0, marker("00BC", "40000014", cylinder.name)).alerts,
    [{"messageKey": "global.direction.W"}],
  )
  equal(run.failures, [])
})

check("p11s", "duplicate Messengers cast keeps the pending add ruling and its tether", () => {
  let run = pull()
  run.log(100.0, Input.cast("8219", boss, None, None))->ignore
  run.log(200.0, tether("00F9", darkAdd, player))->ignore
  run.log(300.0, Input.cast("87D1", darkAdd, None, None))->ignore
  run.log(400.0, Input.cast("8219", boss, None, None))->ignore
  partial(run.tick(6000.0).alerts, [{"messageKey": "tankTether"}])
})

check("p11s", "recovers Letter from impact and ignores late Messengers", () => {
  let run = pull()
  run.log(100.0, Input.action("87D2", boss, None))->ignore
  run.log(200.0, Input.cast("8219", boss, None, None))->ignore
  partial(run.log(300.0, Input.action("8221", boss, None)).alerts, [{"messageKey": "donut"}])
  partial(
    run.log(400.0, Input.action("8225", boss, None)).alerts,
    [{"messageKey": "global.getTowers"}],
  )
})

check("p11s", "Letter impact cancels a pending Dark and Light assignment", () => {
  let run = pull()
  run.log(100.0, Input.cast("81FE", boss, None, None))->ignore
  run.log(200.0, Input.gain("DE3", boss, player, None, None))->ignore
  run.log(300.0, tether("00F0", buddy, player))->ignore
  run.log(400.0, Input.action("87D2", boss, None))->ignore
  equal(run.tick(800.0).alerts, [])
})

check("p11s", "does not restart Dark and Light from late evidence during Letter", () => {
  let run = pull()
  run.log(100.0, Input.cast("87D2", boss, None, None))->ignore
  run.log(200.0, Input.gain("DE3", boss, player, None, None))->ignore
  run.log(300.0, tether("00F0", buddy, player))->ignore
  equal(run.tick(800.0).alerts, [])
})

check("p11s", "a confirming impact preserves the active Dark and Light collection", () => {
  let run = pull()
  run.log(100.0, Input.cast("81FE", boss, None, None))->ignore
  run.log(200.0, Input.gain("DE3", boss, player, None, None))->ignore
  run.log(300.0, tether("00F0", buddy, player))->ignore
  run.log(400.0, Input.action("81FE", boss, None))->ignore
  partial(run.tick(800.0).alerts, [{"messageKey": "lightNear", "values": {"player": "Buddy"}}])
})

[
  ("00EC", "DE1", "lightFar"),
  ("00ED", "DE2", "darkFar"),
  ("00EE", "DE3", "lightFar"),
  ("00EF", "DE4", "darkFar"),
]->Array.forEach(((id, effect, key)) =>
  check("p11s", "resolves the far bond " ++ id ++ " for " ++ effect, () => {
    let run = pull()
    run.log(100.0, Input.cast("81FE", boss, None, None))->ignore
    run.log(200.0, Input.gain(effect, boss, player, None, None))->ignore
    run.log(300.0, tether(id, buddy, player))->ignore
    partial(run.tick(800.0).alerts, [{"messageKey": key, "values": {"player": "Buddy"}}])
    equal(run.failures, [])
  })
)

check("p11s", "uses the actual player and last color before the first tether deadline", () => {
  let run = createDriver(registered, "p11s", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "480", "elapsedMs": 0.0}))->ignore
  run.log(1.0, "ChangePrimaryPlayer 02:10000003:Alpha")->ignore
  run.log(100.0, tether("00F0", buddy, player))->ignore
  run.log(200.0, tether("00F1", alpha, beta))->ignore
  run.log(300.0, Input.gain("DE1", boss, alpha, None, None))->ignore
  run.log(599.0, Input.gain("DE4", boss, alpha, None, None))->ignore
  equal(run.alerts, [])
  partial(
    run.tick(600.0).alerts,
    [
      Replay.raw({
        "messageKey": "darkNear",
        "speechKey": "darkNear",
        "durationMs": 6000.0,
        "values": {"player": "Beta", "role": "unknown"},
      }),
      Replay.raw({"messageKey": "otherNear", "values": {"player1": "Buddy", "player2": "Player"}}),
    ],
  )
  equal(run.tick(700.0).alerts, [])
  equal(run.failures, [])
})

check("p11s", "discards old colors on phase advance and retries after missing evidence", () => {
  let run = pull()
  run.log(100.0, Input.gain("DE1", boss, player, None, None))->ignore
  run.log(200.0, tether("00EC", buddy, player))->ignore
  run.log(300.0, Input.cast("81FE", boss, None, None))->ignore
  run.log(400.0, tether("00F1", player, beta))->ignore
  equal(run.tick(700.0).alerts, [])
  let missing = run.tick(900.0)
  equal(missing.alerts, [])
  partial(missing.ruleTrace, [{"reason": "insufficientEvidence"}])
  run.log(1000.0, Input.gain("DE2", boss, player, None, None))->ignore
  run.log(1100.0, tether("00EC", buddy, player))->ignore
  partial(run.tick(1600.0).alerts, [{"messageKey": "darkFar", "values": {"player": "Buddy"}}])
  equal(run.failures, [])
})

check("p11s", "reads the partner job at delivery and keeps the second pair silent", () => {
  let run = pull()
  run.log(50.0, Input.gain("DE1", boss, player, None, None))->ignore
  run.log(100.0, tether("00EC", player, buddy))->ignore
  run.log(200.0, tether("00ED", beta, alpha))->ignore
  run.log(
    300.0,
    "AddCombatant 03:10000002:Buddy:18:64:0000:00::0:0:1:1:0:0:0:0:100:100:0:0",
  )->ignore
  let current = run.tick(600.0)
  partial(
    current.alerts,
    [
      Replay.raw({"messageKey": "lightFar", "values": {"player": "Buddy", "role": "healer"}}),
      Replay.raw({
        "messageKey": "otherFar",
        "durationMs": 6000.0,
        "values": {"player1": "Alpha", "player2": "Beta"},
      }),
    ],
  )
  equal(
    current.alerts->Array.map((alert: SessionFrame.alert) => alert.speechKey),
    [Some("lightFar"), None],
  )
  equal(run.failures, [])
})

check(
  "p11s",
  "a new phase reopens a completed assignment without reusing the previous pair",
  () => {
    let run = pull()
    run.log(100.0, Input.gain("DE1", boss, player, None, None))->ignore
    run.log(200.0, tether("00EC", player, buddy))->ignore
    partial(run.tick(700.0).alerts, [{"messageKey": "lightFar"}])
    run.log(800.0, Input.cast("81FE", boss, None, None))->ignore
    run.log(900.0, Input.gain("DE2", boss, player, None, None))->ignore
    run.log(1000.0, tether("00EC", alpha, beta))->ignore
    equal(run.tick(1500.0).alerts, [])
    run.log(1600.0, tether("00F0", alpha, player))->ignore
    partial(run.tick(2100.0).alerts, [{"messageKey": "darkNear", "values": {"player": "Alpha"}}])
    equal(run.failures, [])
  },
)

check("p11s", "Divisive accepts an add's impact and spends the boss tell once", () => {
  let fight = pull()
  fight.log(100.0, Input.cast("81EC", boss, None, None))->ignore
  partial(
    fight.log(200.0, Input.action("81EE", lightAdd, None)).alerts,
    [{"messageKey": "healersOut"}],
  )
  equal(fight.log(6000.0, Input.action("81EE", boss, None)).alerts, [])
})

check("p11s", "advances Styx once per cast regardless of target rows", () => {
  let run = pull()
  let styx = Input.cast("8217", boss, None, None)
  partial(run.log(100.0, styx).alerts, [{"messageKey": "styx", "values": {"num": 5}}])
  [0.0, 1.0, 1.0]->Array.forEachWithIndex((targetIndex, index) => {
    let row = Input.action(
      "8217",
      boss,
      Some({actionSequence: "A1", targetIndex, targetCount: 2.0}),
    )
    equal(run.log(5100.0 +. Int.toFloat(index), row).alerts, [])
  })
  partial(run.log(20100.0, styx).alerts, [{"messageKey": "styx", "values": {"num": 6}}])
})

check("p11s", "does not announce displaced partners as a second pair", () => {
  let run = pull()
  run.log(100.0, Input.gain("DE1", boss, player, None, None))->ignore
  run.log(200.0, tether("00F0", buddy, player))->ignore
  run.log(300.0, tether("00F1", alpha, beta))->ignore
  run.log(400.0, tether("00F0", player, alpha))->ignore
  partial(run.tick(700.0).alerts, [{"messageKey": "lightNear", "values": {"player": "Alpha"}}])
})

check("p11s", "waits for a new partner when the old partner retethers", () => {
  let run = pull()
  run.log(100.0, Input.gain("DE1", boss, player, None, None))->ignore
  run.log(200.0, tether("00F0", buddy, player))->ignore
  run.log(300.0, tether("00F1", alpha, buddy))->ignore
  equal(run.tick(700.0).alerts, [])
  run.log(800.0, tether("00F0", beta, player))->ignore
  partial(
    run.tick(1300.0).alerts,
    [
      Replay.raw({"messageKey": "lightNear", "values": {"player": "Beta"}}),
      Replay.raw({"messageKey": "otherNear", "values": {"player1": "Alpha", "player2": "Buddy"}}),
    ],
  )
})

check(
  "p11s",
  "color at the deadline can complete a link before delivery or wait for another link",
  () => {
    let prepare = () => {
      let run = pull()
      run.log(100.0, Input.cast("81FE", boss, None, None))->ignore
      run.log(200.0, tether("00F0", buddy, player))->ignore
      run
    }
    let color = Input.gain("DE3", boss, player, None, None)
    let early = prepare()
    early.log(700.0, color)->ignore
    partial(early.tick(700.0).alerts, [{"messageKey": "lightNear", "dueMs": 700.0}])
    let late = prepare()
    let missing = late.tick(700.0)
    equal(missing.alerts, [])
    partial(missing.ruleTrace, [{"reason": "insufficientEvidence"}])
    equal(late.log(700.0, color).alerts, [])
    equal(late.tick(1200.0).alerts, [])
    late.log(1300.0, tether("00F0", buddy, player))->ignore
    partial(late.tick(1800.0).alerts, [{"messageKey": "lightNear", "dueMs": 1800.0}])
    equal(early.failures, [])
    equal(late.failures, [])
  },
)
