open EncounterTimelineScenario
let boss: Input.actor = {id: "40000001", name: "Barbariccia"}
let you: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let enter = () => {
  let run = createDriver(registration("ew-trial-barbariccia-ex"), "barbariccia-ex", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "430", "elapsedMs": 0.0}))->ignore
  run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  run
}
check(
  "barbariccia-ex",
  "uses the first assignment to predict the later Hair Raid follow-up",
  () => {
    let run = enter()
    partial(
      run.log(100.0, Input.cast("757E", boss, None, None)).alerts,
      [{"messageKey": "global.getIn", "durationMs": 3000.0}],
    )
    partial(
      run.log(2000.0, Input.cast("75A6", boss, None, None)).alerts,
      [{"messageKey": "global.spread"}],
    )
    partial(run.log(4000.0, Input.action("757F", boss, None)).alerts, [{"messageKey": "spreadOut"}])
    partial(
      run.log(20000.0, Input.cast("757C", boss, None, None)).alerts,
      [{"messageKey": "wallThenStack", "durationMs": 5000.0}],
    )
    equal(run.log(22000.0, Input.cast("75A7", boss, None, None)).alerts, [])
    run.log(30000.0, Input.cast("75B2", boss, None, None))->ignore
    partial(run.log(32000.0, Input.cast("757C", boss, None, None)).alerts, [{"messageKey": "wall"}])
  },
)

check(
  "barbariccia-ex",
  "resolves the unmarked partner stack after collecting personal targets",
  () => {
    let run = enter()
    run.log(100.0, Input.cast("75A8", boss, Some(other), None))->ignore
    partial(
      run.log(200.0, Input.cast("7413", boss, Some(you), None)).alerts,
      [{"messageKey": "global.spread"}],
    )
    equal(run.tick(600.0).alerts, [])
    run.log(10000.0, Input.cast("75A8", boss, Some(other), None))->ignore
    equal(run.tick(10499.0).alerts, [])
    partial(run.tick(10500.0).alerts, [{"messageKey": "partnerStackUnmarked"}])
  },
)

check(
  "barbariccia-ex",
  "calls bait middle after the second Blow Away despite an interleaved target row",
  () => {
    let run = enter()
    run.log(234800.0, Input.action("7595", boss, Some({actionSequence: "1A"})))->ignore
    run.log(489000.0, Input.action("7595", boss, Some({actionSequence: "1B"})))->ignore
    run.log(
      489001.0,
      Input.action(
        "7595",
        boss,
        Some({actionSequence: "001a", targetIndex: 1.0, targetCount: 8.0}),
      ),
    )->ignore
    [505000.0, 506500.0, 508000.0]->Array.forEach(at => {
      run.log(at, Input.cast("7596", boss, None, None))->ignore
    })
    partial(
      run.log(509500.0, Input.cast("7596", boss, None, None)).alerts,
      [
        someObject({"messageKey": "baitMiddle"}),
        someObject({"messageKey": "puddleNumber", "severity": "info", "values": {"count": 4.0}}),
      ],
    )
  },
)

check("barbariccia-ex", "a suppressed Trample still observes its personal Boulder", () => {
  let run = enter()
  let boulder = target => Input.cast("759B", boss, Some(target), None)
  run.log(100.0, boulder(other))->ignore
  partial(run.log(200.0, boulder(you)).alerts, [{"messageKey": "flareOnYou"}])
  equal(run.tick(600.0).alerts, [])
  run.log(1100.0, boulder(other))->ignore
  partial(run.tick(1600.0).alerts, [{"messageKey": "global.stackMarker"}])
  equal(run.failures, [])
})
