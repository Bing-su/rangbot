open FieldContentScenario
let registration = registration("dt-eureka-occult-crescent-north-horn")
external combatView: WorldState.queries => CombatContext.world = "%identity"
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
check("occult-crescent-north-horn", "tracks the local phantom level across an event exit", () => {
  let run = createDriver(registration, "north-horn", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "542")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": 24.0,
    }),
  )->ignore
  let jobAt = at => WorldState.queries(run.session.world, at, None)->combatView->PhantomJob.current
  run.log(100.0, "Director 21:80034E6C:80000014:039B:00:00:00")->ignore
  run.log(200.0, Input.gain("1106", player, player, Some("106"), None))->ignore
  equal(
    run.log(300.0, Input.gain("14D0", other, other, Some("1008"), None)).sharedState,
    {"criticalEncounter": "manyMouthsToFeed"},
  )
  equal(jobAt(300.0), Some({PhantomJob.effectId: "1106", level: 6.0}))
  run.log(400.0, "Director 21:80034E6C:80000014:00:00:00:00")->ignore
  equal(
    run.log(500.0, Input.gain("14D0", player, player, Some("1008"), None)).sharedState,
    {"criticalEncounter": Null.null},
  )
  equal(jobAt(500.0), Some({PhantomJob.effectId: "14D0", level: 8.0}))
  run.log(600.0, "Director 21:80034E6C:80000014:389:00:00:00")->ignore
  equal(
    run.session.sharedState->Option.flatMap(state => state->Dict.get("criticalEncounter")),
    Some("twoHeadedAevis"),
  )
  run.log(
    700.0,
    `StatusRemove 1E:14D0:Phantom:0.00:${player.id}:${player.name}:${player.id}:${player.name}:00:50000:50000`,
  )->ignore
  equal(jobAt(700.0), None)
  equal(run.alerts, [])
})
