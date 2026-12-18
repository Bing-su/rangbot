open EncounterTimelineScenario
@module("$project/src/content/encounters/06-ew/trials/thordan-un/timeline.kdl?raw")
external authored: string = "default"
let boss: Input.actor = {id: "40000001", name: "King Thordan"}
let document = readDocument(authored)
let enter = () => {
  let entry = registration("ew-trial-thordan-un")
  let run = createDriver(entry, "thordan-un", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "497", "elapsedMs": 0.0}))->ignore
  run
}
let thrust = (name, id, heading) => {
  let fields = Input.action("89B7", {name, id}, None)->String.split("|")
  fields->Array.setUnsafe(LogLineDefinitions.fieldIndex("21", "heading"), Driver.text(heading))
  fields->Array.join("|")
}
check(
  "thordan-un",
  "loops at the authored Bladedance stage and proceeds on the next wave's spawn",
  () => {
    let start = TimelineReplay.advance(
      createTimeline(document),
      0.0,
      Some("InCombat"),
      Some(dict{"inGameCombat": "1", "isGameEntering": "1"}),
    )
    let knights = TimelineReplay.advance(
      start,
      82400.0,
      Some("Ability"),
      Some(dict{"id": "89BA", "source": boss.name}),
    )
    equal(knights.TimelineState.phaseId, Some("fight/knights"))
    equal(
      TimelineReplay.advance(knights, 299499.0, None, None).TimelineState.phaseId,
      Some("fight/knights"),
    )
    let blades = TimelineReplay.advance(knights, 299500.0, None, None)
    equal(blades.TimelineState.phaseId, Some("fight/blades"))
    contains(
      TimelineRuntime.project(blades, {horizonMs: 20000.0, maxRows: 20.0}).rows,
      someObject({"eventId": "fight/blades/divine-right-2329", "remainingMs": 16100.0}),
    )
    let next = TimelineReplay.advance(
      blades,
      310000.0,
      Some("Ability"),
      Some(dict{"id": "89B7", "source": "Ser Grinnaux"}),
    )
    equal(next.TimelineState.phaseId, Some("fight/storm"))
    contains(
      TimelineRuntime.project(next, {horizonMs: 10000.0, maxRows: 20.0}).rows,
      someObject({"eventId": "fight/storm/hiemal-storm-3596", "remainingMs": 7600.0}),
    )
  },
)

check("thordan-un", "uses the three knight headings at +500ms and consumes the collection", () => {
  let run = enter()
  run.log(82400.0, Input.action("89BA", boss, None))->ignore
  run.log(131000.0, thrust("Ser Ignasse", "40000011", CompassGeometry.pi))->ignore
  run.log(131100.0, thrust("Ser Paulecrain", "40000012", CompassGeometry.pi /. 2.0))->ignore
  run.log(131200.0, thrust("Ser Vellguine", "40000013", CompassGeometry.pi /. 4.0))->ignore
  equal(run.tick(131499.0).alerts, [])
  contains(
    run.tick(131500.0).alerts,
    someObject({"messageKey": "safeThrust", "values": {"first": "NE", "second": "SW"}}),
  )
  equal(run.log(132000.0, thrust("Ser Ignasse", "40000011", CompassGeometry.pi)).alerts, [])
})

check("thordan-un", "does not advance the Knights phase on an older execution's target row", () => {
  let run = enter()
  run.log(1000.0, Input.action("89CB", boss, Some({actionSequence: "A1"})))->ignore
  partial(
    run.log(2000.0, Input.action("89CB", boss, Some({actionSequence: "A2"}))).sharedState,
    {"phase": 4.0},
  )
  let trailing = Input.action(
    "89CB",
    boss,
    Some({actionSequence: "0000a1", targetIndex: 1.0, targetCount: 2.0}),
  )
  partial(run.log(2001.0, trailing).sharedState, {"phase": 4.0})
})
