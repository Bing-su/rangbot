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
