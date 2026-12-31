open EncounterTimelineScenario
@module("$project/src/content/encounters/06-ew/trials/zeromus-ex/timeline.kdl?raw")
external authored: string = "default"
let boss: Input.actor = {id: "40000001", name: "Zeromus"}
let document = readDocument(authored)
let enter = () => {
  let run = createDriver(registration("ew-trial-zeromus-ex"), "zeromus-ex", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "491", "elapsedMs": 0.0}))->ignore
  run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  run
}
let marker = (id, actor, name) => {
  `TargetIcon 1B:${actor}:${name}:0000:0000:${id}:0000:0000:0000`
}
check("zeromus-ex", "restarts the Nostalgia loop at the observed or forced deadline", () => {
  let rift = TimelineReplay.advance(
    createTimeline(document),
    400000.0,
    Some("StartsUsing"),
    Some(dict{"id": "8C0D", "source": boss.name}),
  )
  equal(rift.TimelineState.phaseId, Some("fight/rift"))
  equal(
    TimelineReplay.advance(rift, 514699.0, None, None).TimelineState.phaseId,
    Some("fight/rift"),
  )
  let loop = TimelineReplay.advance(
    rift,
    510000.0,
    Some("Ability"),
    Some(dict{"id": "8B6B", "source": boss.name}),
  )
  equal(loop.TimelineState.phaseId, Some("fight/nostalgia"))
  contains(
    TimelineRuntime.project(loop, {horizonMs: 1000.0, maxRows: 10.0}).rows,
    someObject({"eventId": "fight/nostalgia/bury-1-10239", "remainingMs": 800.0}),
  )
  equal(
    TimelineReplay.advance(rift, 514700.0, None, None).TimelineState.phaseId,
    Some("fight/nostalgia"),
  )
})

check(
  "zeromus-ex",
  "uses the actual Dark Beckons target when both buster markers arrive first",
  () => {
    let run = enter()
    run.log(1000.0, marker("016C", "10000004", "TankOne"))->ignore
    run.log(1001.0, marker("016C", "10000005", "TankTwo"))->ignore
    contains(
      run.log(1120.0, marker("003E", "10000002", "StackTarget")).alerts,
      someObject({"messageKey": "global.stackOnPlayer", "values": {"player": "StackTarget"}}),
    )
  },
)

check("zeromus-ex", "switches stack marker behavior on the surviving Rend the Rift impact", () => {
  let run = enter()
  run.log(1000.0, Input.action("8C0D", boss, None))->ignore
  contains(
    run.log(3000.0, marker("003E", "10000002", "StackTarget")).alerts,
    someObject({"messageKey": "global.stackMarker"}),
  )
})

check("zeromus-ex", "Sable Thread damage alone does not spend the first six-hit stack", () => {
  let run = enter()
  run.log(500.0, Input.action("8B38", boss, None))->ignore
  let (first, _) = Input.twoTargetRows("8AEF", boss, "A1")
  partial(
    run.log(1000.0, first).alerts,
    [{"messageKey": "lineStackOn", "values": {"count": 6.0, "player": "First Player"}}],
  )
})

check("zeromus-ex", "counts each Sable Thread but names only its current primary", () => {
  let run = enter()
  let (first, secondary) = Input.twoTargetRows("8AEF", boss, "A1")
  equal(run.log(1000.0, secondary).alerts, [])
  partial(
    run.log(1100.0, first).alerts,
    [{"messageKey": "lineStackOn", "values": {"count": 6.0, "player": "First Player"}}],
  )
  equal(run.log(1200.0, first).alerts, [])
  let player: Input.actor = {id: "10000001", name: "Player"}
  partial(
    run.log(
      2000.0,
      Input.action("8AEF", boss, Some({target: player, actionSequence: "A2"})),
    ).alerts,
    [{"messageKey": "lineStackOnYou", "values": {"count": 7.0}}],
  )
  equal(run.log(2001.0, first).alerts, [])
})

check(
  "zeromus-ex",
  "closes a missing primary at damage without losing the Sable Thread count",
  () => {
    let run = enter()
    let (first, secondary) = Input.twoTargetRows("8AEF", boss, "A1")
    run.log(1000.0, secondary)->ignore
    run.log(42000.0, Input.action("8B38", boss, None))->ignore
    equal(run.log(42100.0, first).alerts, [])
    let (next, _) = Input.twoTargetRows("8AEF", boss, "A2")
    partial(
      run.log(329000.0, next).alerts,
      [{"messageKey": "lineStackOn", "values": {"count": 7.0}}],
    )
  },
)

check("zeromus", "names only the primary Sable Thread target", () => {
  let run = createDriver(registration("ew-trial-zeromus"), "zeromus", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "490")))->ignore
  let (first, secondary) = Input.twoTargetRows("8AEF", boss, "A1")
  equal(run.log(1000.0, secondary).alerts, [])
  partial(
    run.log(1100.0, first).alerts,
    [{"messageKey": "sableThread", "values": {"player": "First Player"}}],
  )
  equal(run.log(1200.0, first).alerts, [])
})

check(
  "zeromus",
  "closes a missing primary on Sable Thread damage and accepts the next cast",
  () => {
    let run = createDriver(registration("ew-trial-zeromus"), "zeromus", None, None)
    run.next(Driver.wire(Input.zone(1.0, 0.0, "490")))->ignore
    let (first, secondary) = Input.twoTargetRows("8AEF", boss, "A1")
    run.log(31000.0, secondary)->ignore
    run.log(38800.0, Input.action("8AEE", boss, None))->ignore
    equal(run.log(38900.0, first).alerts, [])
    let (next, _) = Input.twoTargetRows("8AEF", boss, "A2")
    partial(
      run.log(352000.0, next).alerts,
      [{"messageKey": "sableThread", "values": {"player": "First Player"}}],
    )
  },
)

check(
  "zeromus-ex",
  "alarms the local player to stop all actions three seconds before Acceleration Bomb expires",
  () => {
    let run = enter()
    let player: Input.actor = {id: "10000001", name: "Player"}
    let other: Input.actor = {id: "10000002", name: "Other"}
    run.log(1000.0, Input.gain("A61", boss, other, Some("00"), Some(10.0)))->ignore
    run.log(2000.0, Input.gain("A61", boss, player, Some("00"), Some(10.0)))->ignore
    equal(run.tick(8999.0).alerts, [])
    partial(run.tick(9000.0).alerts, [{"messageKey": "global.stopEverything", "severity": "alarm"}])
  },
)

check("zeromus-ex", "reschedules Forked Lightning and skips an early removal", () => {
  let run = enter()
  let player: Input.actor = {id: "10000001", name: "Player"}
  let lightning = Input.gain("ED7", boss, player, Some("00"), Some(12.0))
  run.log(100.0, lightning)->ignore
  run.log(1100.0, lightning)->ignore
  equal(run.tick(6100.0).alerts, [])
  partial(run.tick(7100.0).alerts, [{"messageKey": "forkedLightning", "dueMs": 7100.0}])
  run.log(15000.0, lightning)->ignore
  run.log(
    16000.0,
    "StatusRemove 1E:ED7:Effect:0.00:40000001:Zeromus:10000001:Player:00:50000:50000",
  )->ignore
  equal(run.tick(21000.0).alerts, [])
})

check(
  "zeromus-ex",
  "excludes the lightning player from the stack before the spread reminder",
  () => {
    let run = enter()
    let player: Input.actor = {id: "10000001", name: "Player"}
    run.log(100.0, Input.gain("ED7", boss, player, Some("00"), Some(12.0)))->ignore
    run.log(200.0, marker("003E", "10000002", "StackTarget"))->ignore
    equal(run.tick(1200.0).alerts, [])
    partial(run.tick(6100.0).alerts, [{"messageKey": "forkedLightning", "dueMs": 6100.0}])
  },
)

check(
  "zeromus-ex",
  "a silent stack spends lightning but keeps both busters until Dark Matter hits",
  () => {
    let run = enter()
    let player: Input.actor = {id: "10000001", name: "Player"}
    let stack = time => run.log(time, marker("003E", player.id, player.name)).alerts
    run.log(100.0, marker("016C", "10000004", "TankOne"))->ignore
    run.log(110.0, marker("016C", "10000005", "TankTwo"))->ignore
    run.log(120.0, Input.gain("ED7", boss, player, Some("00"), Some(8.0)))->ignore
    equal(stack(150.0), [])
    run.tick(2200.0)->ignore
    partial(stack(11000.0), [{"messageKey": "global.stackOnYou", "dueMs": 11000.0}])
    run.log(12000.0, Input.action("8B84", boss, None))->ignore
    equal(stack(22000.0), [])
    equal(run.tick(22999.0).alerts, [])
    partial(run.tick(23000.0).alerts, [{"messageKey": "global.stackOnYou", "dueMs": 23000.0}])
    equal(run.failures, [])
  },
)

check(
  "zeromus-ex",
  "Dark Matter can invalidate a stack while the one-second wait is pending",
  () => {
    let run = enter()
    run.log(100.0, marker("003E", "10000002", "StackTarget"))->ignore
    run.log(1099.0, Input.action("8B84", boss, None))->ignore
    equal(run.tick(1100.0).alerts, [])
    equal(run.failures, [])
  },
)

[
  ("cast", Input.cast("8C0D", boss, None, None)),
  ("impact", Input.action("8C0D", boss, None)),
]->Array.forEach(((kind, rift)) =>
  check(
    "zeromus-ex",
    "Rend the Rift " ++ kind ++ " invalidates only the pending stack call",
    () => {
      let run = enter()
      let stack = marker("003E", "10000002", "StackTarget")
      run.log(100.0, stack)->ignore
      run.log(1099.0, rift)->ignore
      equal(run.tick(1100.0).alerts, [])
      contains(run.log(1200.0, stack).alerts, someObject({"messageKey": "global.stackMarker"}))
      equal(run.failures, [])
    },
  )
)

check("zeromus-ex", "a stale primary cannot spend a newer pending Sable Thread", () => {
  let run = enter()
  let (oldPrimary, oldSecondary) = Input.twoTargetRows("8AEF", boss, "A1")
  let (primary, secondary) = Input.twoTargetRows("8AEF", boss, "A2")
  run.log(1000.0, oldSecondary)->ignore
  run.log(2000.0, secondary)->ignore
  equal(run.log(2100.0, oldPrimary).alerts, [])
  partial(
    run.log(2200.0, primary).alerts,
    [{"messageKey": "lineStackOn", "values": {"count": 7.0, "player": "First Player"}}],
  )
})

check("zeromus", "a stale primary cannot spend a newer pending Sable Thread", () => {
  let run = createDriver(registration("ew-trial-zeromus"), "zeromus", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "490")))->ignore
  let (oldPrimary, oldSecondary) = Input.twoTargetRows("8AEF", boss, "A1")
  let (primary, secondary) = Input.twoTargetRows("8AEF", boss, "A2")
  run.log(1000.0, oldSecondary)->ignore
  run.log(2000.0, secondary)->ignore
  equal(run.log(2100.0, oldPrimary).alerts, [])
  partial(
    run.log(2200.0, primary).alerts,
    [{"messageKey": "sableThread", "values": {"player": "First Player"}}],
  )
})
