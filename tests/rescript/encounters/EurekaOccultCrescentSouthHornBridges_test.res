open FieldContentScenario
let registration = registration("dt-eureka-occult-crescent-south-horn")
let southHorn = registration
let player: Input.actor = {id: "10000001", name: "Player"}
let bhoot: Input.actor = {id: "40000001", name: "Tower Bhoot"}
let seal = room => Driver.text("SystemLogMessage 29:00:7DC:00:" ++ room) ++ ":00"
let position = (id, y) => `261 105:Change:${id}:PosX:0:PosY:${Driver.text(y)}:PosZ:0`
let enter = (job, ~room="1454", ()) => {
  let run = createDriver(southHorn, "pronged-passage", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4E4")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": job,
    }),
  )->ignore
  run.log(100.0, seal(room))->ignore
  run
}
check(
  "occult-crescent-south-horn-bridges",
  "alarms tanks on the same bridge and tells ranged interrupters which bridge to cover",
  () => {
    let tank = enter(19.0, ())
    tank.log(200.0, position(player.id, 300.0))->ignore
    tank.log(300.0, position(bhoot.id, 335.0))->ignore
    equal(tank.log(400.0, Input.cast("A903", bhoot, None, None)).alerts, [])
    tank.log(500.0, position(bhoot.id, 300.0))->ignore
    partial(
      tank.log(600.0, Input.cast("A903", bhoot, None, None)).alerts,
      [{"messageKey": "interruptBhoot", "severity": "alarm", "dueMs": 600.0}],
    )
    equal(tank.session.positionRequests, [])
    let ranged = enter(23.0, ())
    ranged.log(200.0, position(bhoot.id, 335.0))->ignore
    partial(
      ranged.log(300.0, Input.cast("A903", bhoot, None, None)).alerts,
      [{"messageKey": "interruptBhoot.south", "severity": "info", "dueMs": 300.0}],
    )
    equal(ranged.session.positionRequests, [])
  },
)

check(
  "occult-crescent-south-horn-bridges",
  "uses one missing-evidence request for the Bhoot and the local tank",
  () => {
    let run = enter(19.0, ())
    let frame = run.log(300.0, Input.cast("A903", bhoot, None, None))
    let request = run.request(Some(frame))
    partial(request, {"actorIds": [bhoot.id, player.id], "timeoutMs": 750.0})
    equal(frame.alerts, [])
    let result = run.reply(
      400.0,
      request,
      PositionQuery.Positions({
        positions: [
          {actorId: bhoot.id, x: -10.0, y: 310.0, sampledAtMs: 390.0},
          {actorId: player.id, x: -10.0, y: 299.0, sampledAtMs: 390.0},
        ],
      }),
    )
    partial(result.alerts, [{"messageKey": "interruptBhoot", "severity": "alarm"}])
  },
)

check(
  "occult-crescent-south-horn-bridges",
  "calls Romeo’s Ballad on the sixth distinct idol on the local bridge",
  () => {
    let run = enter(24.0, ())
    run.log(200.0, position(player.id, 300.0))->ignore
    run.log(210.0, Input.gain("110B", player, player, Some("602"), None))->ignore
    [
      "40000200",
      "40000201",
      "40000202",
      "40000203",
      "40000204",
      "40000205",
    ]->Array.forEachWithIndex((id, ordinal) => {
      let index = Int.toFloat(ordinal)
      let at = 300.0 +. index *. 30.0
      run.log(at, position(id, 301.0))->ignore
      let dense: Input.actor = {id, name: "Tower Idol"}
      run.log(at +. 1.0, Input.cast("A61F", dense, None, None))->ignore
      run.log(at +. 2.0, Input.cast("A61F", dense, None, None))->ignore
    })
    partial(run.alerts, [{"messageKey": "romeosBallad", "dueMs": 451.0}])
    equal(run.session.positionRequests, [])
  },
)

check(
  "occult-crescent-south-horn-bridges",
  "uses the shared stack marker only while Pronged Passage owns the timeline",
  () => {
    let run = enter(19.0, ~room="1451", ())
    let stack = "TargetIcon 1B:10000002:Partner:0000:0000:0064:0000:0000:0000"
    equal(run.log(200.0, stack).alerts, [])
    equal(run.session.positionRequests, [])
    run.log(300.0, seal("1454"))->ignore
    run.log(400.0, position(player.id, 303.0))->ignore
    run.log(500.0, position("10000002", 337.0))->ignore
    equal(run.log(600.0, stack).alerts, [])
    run.log(700.0, position("10000002", 304.0))->ignore
    partial(
      run.log(800.0, stack).alerts,
      [{"messageKey": "global.stackOnPlayer", "values": {"player": "Partner"}}],
    )
  },
)

check(
  "occult-crescent-south-horn-bridges",
  "uses the 25-second Toxic Minerals timer and filters out a known ineligible phantom job",
  () => {
    let run = enter(24.0, ())
    let guardian: Input.actor = {id: "40000002", name: "Guardian Golem"}
    run.log(200.0, Input.gain("1106", player, player, Some("102"), None))->ignore
    run.log(300.0, Input.gain("115C", guardian, player, Some("0"), Some(25.0)))->ignore
    equal(run.tick(5800.0).alerts, [])
    run.log(6000.0, Input.gain("1110", player, player, Some("502"), None))->ignore
    run.log(6100.0, Input.gain("115C", guardian, player, Some("0"), Some(25.0)))->ignore
    equal(run.tick(11599.0).alerts, [])
    partial(run.tick(11600.0).alerts, [{"messageKey": "oracleRecuperation", "dueMs": 11600.0}])
  },
)
