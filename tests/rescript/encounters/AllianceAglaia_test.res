open EncounterTimelineScenario
@module("$project/src/content/encounters/06-ew/alliance/aglaia/timeline.kdl?raw")
external timeline: string = "default"
let rhalgr: Input.actor = {id: "40000001", name: "Rhalgr"}
let naldthal: Input.actor = {id: "40000002", name: "Nald'thal"}
let nald: Input.actor = {id: "40000003", name: "Nald"}
let me: Input.actor = {id: "10000001", name: "Player"}
let entry = registration("ew-alliance-aglaia")
let pull = () => {
  let run = createDriver(entry, "aglaia", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "41E", "elapsedMs": 0.0}))->ignore
  run.log(1.0, `ChangePrimaryPlayer 02:${Driver.text(me.id)}:${Driver.text(me.name)}`)->ignore
  run
}
check("aglaia", "starts each Nald’thal route at the time indicated by its own prelude", () => {
  let idle = createTimeline(readDocument(timeline))
  let opening = TimelineReplay.advance(
    idle,
    100.0,
    Some("SystemLogMessage"),
    Some(dict{"id": "7DC", "param1": "1052"}),
  )
  let scales = TimelineReplay.advance(
    opening,
    350000.0,
    Some("StartsUsing"),
    Some(dict{"id": "7125", "source": naldthal.name}),
  )
  equal(scales.TimelineState.phaseId, Some("naldthal/scales"))
  let wayward = TimelineReplay.advance(
    scales,
    506000.0,
    Some("Ability"),
    Some(dict{"id": "710D", "source": naldthal.name}),
  )
  equal(wayward.TimelineState.phaseId, Some("naldthal/wayward"))
  contains(
    TimelineRuntime.project(wayward, {horizonMs: 9000.0, maxRows: 8.0}).rows,
    someObject({"eventId": "naldthal/wayward/wayward-soul-80034", "remainingMs": 5100.0}),
  )
  let firedUp = TimelineReplay.advance(
    scales,
    509500.0,
    Some("StartsUsing"),
    Some(dict{"id": "7112", "source": naldthal.name}),
  )
  equal(firedUp.TimelineState.phaseId, Some("naldthal/final"))
  contains(
    TimelineRuntime.project(firedUp, {horizonMs: 9000.0, maxRows: 8.0}).rows,
    someObject({"eventId": "naldthal/final/fired-up-i-81635", "remainingMs": 4000.0}),
  )
  equal(
    TimelineReplay.advance(wayward, 577900.0, None, None).TimelineState.phaseId,
    Some("naldthal/final"),
  )
})

[(575900.0, "70E8"), (578900.0, "70E9")]->Array.forEach(((atMs, id)) =>
  check(
    "aglaia",
    `aligns the final Wayward Soul rotation on As Above, So Below at ${Driver.text(atMs)}`,
    () => {
      let idle = createTimeline(readDocument(timeline))
      let opening = TimelineReplay.advance(
        idle,
        100.0,
        Some("SystemLogMessage"),
        Some(dict{"id": "7DC", "param1": "1052"}),
      )
      let scales = TimelineReplay.advance(
        opening,
        350000.0,
        Some("StartsUsing"),
        Some(dict{"id": "7125", "source": naldthal.name}),
      )
      let wayward = TimelineReplay.advance(
        scales,
        506000.0,
        Some("Ability"),
        Some(dict{"id": "710D", "source": naldthal.name}),
      )
      let final = TimelineReplay.advance(
        wayward,
        atMs,
        Some("Ability"),
        Some(dict{"id": id, "source": naldthal.name}),
      )
      equal(final.TimelineState.phaseId, Some("naldthal/final"))
      contains(
        TimelineRuntime.upcoming(final, 10.0),
        someObject({
          "eventId": "naldthal/final/once-above-ever-below-80844",
          "remainingMs": 14200.0,
        }),
      )
    },
  )
)

check("aglaia", "adds the meteor instruction only while Broken World is active", () => {
  let run = pull()
  run.log(70000.0, Input.cast("70A6", rhalgr, None, None))->ignore
  partial(
    run.log(89999.0, Input.cast("70A9", rhalgr, None, None)).alerts,
    [{"messageKey": "redHalfAway"}],
  )
  partial(
    run.log(90000.0, Input.cast("70A9", rhalgr, None, None)).alerts,
    [{"messageKey": "redHalf"}],
  )
})

check(
  "aglaia",
  "waits for the matching stack color when the effect is delivered before the cast",
  () => {
    let run = pull()
    run.log(91000.0, Input.action("73AC", nald, Some({target: me})))->ignore
    run.log(91000.0, Input.cast("73AB", naldthal, None, None))->ignore
    equal(run.tick(91499.0).alerts, [])
    partial(
      run.tick(91500.0).alerts,
      [{"messageKey": "lineStackOn", "values": {"player": me.name}}],
    )
    run.log(110000.0, Input.action("73AC", nald, Some({target: me})))->ignore
    equal(run.tick(110500.0).alerts, [])
  },
)

check("aglaia", "names only the primary target at the first Far-flung Fire deadline", () => {
  let run = pull()
  let (primary, secondary) = Input.twoTargetRows("73AC", nald, "0012")
  run.log(91000.0, secondary)->ignore
  run.log(91100.0, Input.cast("73AB", naldthal, None, None))->ignore
  run.log(91400.0, primary)->ignore
  partial(
    run.tick(91500.0).alerts,
    [{"messageKey": "lineStackOn", "values": {"player": "First Player"}}],
  )
  equal(run.tick(91900.0).alerts, [])
})

check("aglaia", "keeps the stack generic when only a secondary target is known", () => {
  let run = pull()
  let (_, secondary) = Input.twoTargetRows("73AC", nald, "0013")
  run.log(91000.0, Input.cast("73AB", naldthal, None, None))->ignore
  run.log(91100.0, secondary)->ignore
  partial(run.tick(91600.0).alerts, [{"messageKey": "lineStack"}])
})

check("aglaia", "Far-flung Fire accepts a color exactly one second old at delivery", () => {
  let run = pull()
  run.log(90000.0, Input.cast("73AB", naldthal, None, None))->ignore
  run.log(90500.0, Input.action("73AC", nald, Some({target: me, actionSequence: "A1"})))->ignore
  partial(run.tick(91000.0).alerts, [{"messageKey": "lineStackOn"}])
  run.log(92000.0, Input.cast("73AB", naldthal, None, None))->ignore
  run.log(92501.0, Input.action("73AC", nald, Some({target: me, actionSequence: "A2"})))->ignore
  equal(run.tick(93001.0).alerts, [])
})

check("aglaia", "keeps each cleave's personal rows until that cleave calls", () => {
  let run = pull()
  let other: Input.actor = {id: "10000002", name: "Other"}
  let bolt = target => Input.cast("70B4", rhalgr, Some(target), None)
  run.log(100.0, bolt(other))->ignore
  run.log(150.0, Input.cast("711D", naldthal, Some(other), None))->ignore
  run.log(399.0, bolt(me))->ignore
  partial(run.tick(400.0).alerts, [{"messageKey": "global.tankCleaveOnYou"}])
  partial(run.tick(450.0).alerts, [{"messageKey": "global.avoidTankCleaves", "severity": "info"}])
  run.log(500.0, bolt(me))->ignore
  equal(run.tick(800.0).alerts, [])
  run.log(1100.0, bolt(other))->ignore
  partial(run.tick(1400.0).alerts, [{"messageKey": "global.tankCleaveOnYou"}])
  run.log(2100.0, bolt(other))->ignore
  partial(run.tick(2400.0).alerts, [{"messageKey": "global.avoidTankCleaves"}])
  run.log(3100.0, bolt(me))->ignore
  partial(run.tick(3400.0).alerts, [{"messageKey": "global.tankCleaveOnYou"}])
  equal(run.failures, [])
})

check("aglaia", "counts Beacon only when each delayed call runs", () => {
  let run = pull()
  let beacon = Input.cast("70B8", rhalgr, None, None)
  run.log(100.0, beacon)->ignore
  run.log(200.0, beacon)->ignore
  partial(run.tick(5100.0).alerts, [{"messageKey": "global.knockback"}])
  partial(run.tick(5200.0).alerts, [{"messageKey": "knockbackOrbs"}])
  equal(run.failures, [])
})
