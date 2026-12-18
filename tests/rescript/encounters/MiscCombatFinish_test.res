open EncounterTimelineScenario
[
  ("ew-alliance-aglaia", "104D", "104E", "emissary/main"),
  ("ew-alliance-euphrosyne", "10A9", "10AB", "althyk-and-nymeia/main"),
  ("ew-alliance-thaleia", "1169", "116A", "llymlaen/opening"),
  ("ew-dungeon-the-tower-of-zot", "E95", "E96", "sanduruva/opening"),
]->Array.forEach(((id, first, next, phase)) =>
  check("combat-finish", `finishes ${id} on game-combat exit and starts the next arena`, () => {
    let entry = registration(id)

    let run = createDriver(entry, id, None, None)
    run.next(
      Driver.wire({
        "kind": "zoneSnapshot",
        "zoneId": EncounterScenario.at(entry.zoneIds, 0),
        "elapsedMs": 0.0,
      }),
    )->ignore
    run.log(1000.0, `SystemLogMessage 29:80000001:7DC:0:${first}:F`)->ignore
    run.log(1100.0, "260 104:0:0:1:1")->ignore
    equal(run.upcoming()->Array.length > 0, true)
    run.log(1200.0, "260 104:1:1:1:1")->ignore
    run.log(1300.0, "260 104:0:1:1:0")->ignore
    equal(run.upcoming()->Array.length > 0, true)
    run.log(1500.0, "260 104:0:0:0:1")->ignore
    equal(running(run.session), Some(false))
    equal(run.upcoming(), [])
    equal(run.tick(40000.0).alerts, [])
    run.log(41000.0, `SystemLogMessage 29:80000001:7DC:0:${next}:F`)->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some(phase),
    )
  })
)
