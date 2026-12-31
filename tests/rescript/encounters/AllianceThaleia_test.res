open EncounterTimelineScenario
@module("$project/src/content/encounters/06-ew/alliance/thaleia/timeline.kdl?raw")
external timeline: string = "default"
let eulogia: Input.actor = {id: "40000001", name: "Eulogia"}
let you: Input.actor = {id: "10000001", name: "Player"}
let second: Input.actor = {id: "10000002", name: "Other"}
let third: Input.actor = {id: "10000003", name: "Third"}
let marker = (target: Input.actor, id) =>
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:0000:0000:0000`
let entry = registration("ew-alliance-thaleia")
let start = (~job=JobIds.jobIds.whm->Int.toFloat, ()) => {
  let run = createDriver(entry, "thaleia", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "49A", "elapsedMs": 0.0}))->ignore
  run.next(
    Driver.wire({"kind": "playerSnapshot", "playerId": you.id, "job": job, "elapsedMs": 1.0}),
  )->ignore
  run
}
check("thaleia", "resolves Rhyton once on the third target and alarms a marked healer", () => {
  let run = start()
  equal(run.log(100.0, marker(second, "01D7")).alerts, [])
  equal(run.log(200.0, marker(third, "01D7")).alerts, [])
  partial(
    run.log(300.0, marker(you, "01D7")).alerts,
    [{"messageKey": "global.tankCleaveOnYou", "severity": "alarm"}],
  )
  equal(run.tick(800.0).alerts, [])
})

check("thaleia", "uses the observed Sunbeam target when trailing marks are absent", () => {
  let run = start(~job=JobIds.jobIds.pld->Int.toFloat, ())
  run.log(100.0, marker(you, "0158"))->ignore
  equal(run.tick(599.0).alerts, [])
  partial(run.tick(600.0).alerts, [{"messageKey": "global.tankCleaveOnYou", "severity": "alert"}])
})

check("thaleia", "combines three Eulogia forms and resets the route after the third cast", () => {
  let run = start()
  partial(
    run.log(100.0, Input.cast("8A0A", eulogia, None, None)).alerts,
    [{"messageKey": "formDirection.Left", "durationMs": 4000.0}],
  )
  partial(
    run.log(200.0, Input.cast("8A0E", eulogia, None, None)).alerts,
    [{"messageKey": "formDirection.Right", "durationMs": 4000.0}],
  )
  partial(
    run.log(300.0, Input.cast("8A12", eulogia, None, None)).alerts,
    [
      {
        "messageKey": "formSequence",
        "severity": "info",
        "durationMs": 19000.0,
        "values": {"form1": "Left", "form2": "Right", "form3": "Inside"},
      },
    ],
  )
  run.log(10000.0, Input.cast("8A0A", eulogia, None, None))->ignore
  partial(
    run.log(12000.0, Input.cast("8A12", eulogia, None, None)).alerts,
    [{"messageKey": "formDirection.Inside", "durationMs": 4000.0}],
  )
  partial(
    run.log(20000.0, Input.cast("8A0D", eulogia, None, None)).alerts,
    [{"messageKey": "formDirection.Right", "durationMs": 4000.0}],
  )
})

["8A08", "8A16"]->Array.forEach(boundary =>
  check("thaleia", `does not reuse Eulogia forms across boundary ${boundary}`, () => {
    let run = start()
    run.log(100.0, Input.cast("8A0A", eulogia, None, None))->ignore
    run.log(200.0, Input.cast("8A0E", eulogia, None, None))->ignore
    run.log(5000.0, Input.action(boundary, eulogia, None))->ignore
    run.log(10000.0, Input.cast("8A0B", eulogia, None, None))->ignore
    partial(
      run.log(12000.0, Input.cast("8A12", eulogia, None, None)).alerts,
      [{"messageKey": "formDirection.Inside", "durationMs": 4000.0}],
    )
  })
)

check("thaleia", "runs Thaliak's loop on the expected or observed clock", () => {
  let idle = createTimeline(readDocument(timeline))
  let opening = TimelineReplay.advance(
    idle,
    0.0,
    Some("SystemLogMessage"),
    Some(dict{"id": "7DC", "param1": "1169"}),
  )
  let scheduled = TimelineReplay.advance(opening, 442100.0, None, None)
  equal(scheduled.TimelineState.phaseId, Some("thaliak/rotation"))
  let observed = TimelineReplay.advance(
    opening,
    430000.0,
    Some("Ability"),
    Some(dict{"id": "88C9", "source": "Thaliak"}),
  )
  equal(observed.TimelineState.phaseId, Some("thaliak/rotation"))
  let firstRotationRow = frame =>
    EncounterScenario.at(
      TimelineRuntime.project(frame, {horizonMs: 30000.0, maxRows: 15.0}).rows,
      1,
    )
  partial(
    firstRotationRow(scheduled),
    {"eventId": "thaliak/rotation/tetraktys-1-12809", "remainingMs": 8000.0},
  )
  partial(
    firstRotationRow(observed),
    {"eventId": "thaliak/rotation/tetraktys-1-12809", "remainingMs": 8000.0},
  )
})

check("thaleia", "uses seals for arena changes and Lofty Peaks for Oschon's second phase", () => {
  let idle = createTimeline(readDocument(timeline))
  let llymlaen = TimelineReplay.advance(
    idle,
    0.0,
    Some("SystemLogMessage"),
    Some(dict{"id": "7DC", "param1": "116A"}),
  )
  equal(llymlaen.TimelineState.phaseId, Some("llymlaen/opening"))
  let oschon = TimelineReplay.advance(
    llymlaen,
    300000.0,
    Some("SystemLogMessage"),
    Some(dict{"id": "7DC", "param1": "116B"}),
  )
  equal(oschon.TimelineState.phaseId, Some("oschon/opening"))
  let grown = TimelineReplay.advance(
    oschon,
    405000.0,
    Some("StartsUsing"),
    Some(dict{"id": "89A7", "source": "Oschon"}),
  )
  equal(grown.TimelineState.phaseId, Some("oschon-grown/opening"))
  partial(
    EncounterScenario.at(
      TimelineRuntime.project(grown, {horizonMs: 10000.0, maxRows: 6.0}).rows,
      0,
    ),
    {"eventId": "oschon-grown/opening/lofty-peaks-35050", "remainingMs": 5000.0},
  )
  equal(
    TimelineReplay.advance(
      grown,
      520000.0,
      Some("SystemLogMessage"),
      Some(dict{"id": "7DE"}),
    ).TimelineState.running,
    false,
  )
})

check(
  "thaleia",
  "selects Eulogia's late variants after the opening and replaces the previous route",
  () => {
    let idle = createTimeline(readDocument(timeline))
    let opening = TimelineReplay.advance(
      idle,
      0.0,
      Some("SystemLogMessage"),
      Some(dict{"id": "7DC", "param1": "116D"}),
    )
    let early = TimelineReplay.advance(
      opening,
      169700.0,
      Some("StartsUsing"),
      Some(dict{"id": "8A3B", "source": "Eulogia"}),
    )
    equal(early.TimelineState.phaseId, Some("eulogia/opening"))
    let first = TimelineReplay.advance(
      early,
      420300.0,
      Some("Ability"),
      Some(dict{"id": "8A08", "source": "Eulogia"}),
    )
    equal(first.TimelineState.phaseId, Some("eulogia-repeat/quintessence"))
    let solarFans = TimelineReplay.advance(
      first,
      470000.0,
      Some("StartsUsing"),
      Some(dict{"id": "8A3B", "source": "Eulogia"}),
    )
    equal(solarFans.TimelineState.phaseId, Some("eulogia-repeat/solar-fans"))
    let tridents = TimelineReplay.advance(
      solarFans,
      482000.0,
      Some("StartsUsing"),
      Some(dict{"id": "8A4E", "source": "Eulogia"}),
    )
    equal(tridents.TimelineState.phaseId, Some("eulogia-repeat/torrential-tridents"))
    let rows = TimelineRuntime.project(tridents, {horizonMs: 10000.0, maxRows: 6.0}).rows
    partial(
      EncounterScenario.at(rows, 0),
      {
        "eventId": "eulogia-repeat/torrential-tridents/torrential-tridents-53020",
        "remainingMs": 2000.0,
      },
    )
    equal(rows->Array.some(({eventId}) => eventId->String.includes("solar-fans")), false)
  },
)

check(
  "thaleia",
  "keeps Eulogia's opening gate and the repeat's 100 millisecond reentry boundary",
  () => {
    let idle = createTimeline(readDocument(timeline))
    let opening = TimelineReplay.advance(
      idle,
      0.0,
      Some("SystemLogMessage"),
      Some(dict{"id": "7DC", "param1": "116D"}),
    )
    let fansCast = dict{"id": "8A3B", "source": "Eulogia"}
    let early = TimelineReplay.advance(opening, 399999.0, Some("StartsUsing"), Some(fansCast))
    equal(early.TimelineState.phaseId, Some("eulogia/opening"))
    let first = TimelineReplay.advance(early, 400000.0, Some("StartsUsing"), Some(fansCast))
    equal(first.TimelineState.phaseId, Some("eulogia-repeat/solar-fans"))
    let duplicate = TimelineReplay.advance(first, 400099.0, Some("StartsUsing"), Some(fansCast))
    partial(
      EncounterScenario.at(
        TimelineRuntime.project(duplicate, {horizonMs: 4000.0, maxRows: 5.0}).rows,
        0,
      ),
      {"remainingMs": 2901.0},
    )
    let repeated = TimelineReplay.advance(duplicate, 400100.0, Some("StartsUsing"), Some(fansCast))
    partial(
      EncounterScenario.at(
        TimelineRuntime.project(repeated, {horizonMs: 4000.0, maxRows: 5.0}).rows,
        0,
      ),
      {"remainingMs": 3000.0},
    )
  },
)

check("thaleia", "an earlier Rhyton timeout cannot consume the next Sunbeam group", () => {
  let run = start()
  run.log(100.0, marker(second, "01D7"))->ignore
  run.log(200.0, marker(third, "01D7"))->ignore
  partial(run.log(300.0, marker(you, "01D7")).alerts, [{"messageKey": "global.tankCleaveOnYou"}])
  run.log(400.0, marker(second, "0158"))->ignore
  run.log(500.0, marker(third, "0158"))->ignore
  equal(run.tick(899.0).alerts, [])
  partial(run.tick(900.0).alerts, [{"messageKey": "tankCleaves", "dueMs": 900.0}])
})

check("thaleia", "the third distinct target can still join at the exact fallback deadline", () => {
  let run = start()
  run.log(100.0, marker(second, "01D7"))->ignore
  equal(run.log(200.0, marker(second, "01D7")).alerts, [])
  equal(run.log(600.0, marker(third, "01D7")).alerts, [])
  partial(run.log(600.0, marker(you, "01D7")).alerts, [{"messageKey": "global.tankCleaveOnYou"}])
  equal(run.tick(600.0).alerts, [])
})

check("thaleia", "a repeated second form replaces its slot but cannot supply the first", () => {
  let run = start()
  let cast = (at, id) => run.log(at, Input.cast(id, eulogia, None, None)).alerts
  cast(100.0, "8A0E")->ignore
  cast(200.0, "8A0B")->ignore
  partial(cast(300.0, "8A12"), [{"messageKey": "formDirection.Inside"}])
  cast(400.0, "8A0A")->ignore
  cast(500.0, "8A0B")->ignore
  cast(600.0, "8A0E")->ignore
  partial(
    cast(700.0, "8A12"),
    [
      {
        "messageKey": "formSequence",
        "values": {"form1": "Left", "form2": "Right", "form3": "Inside"},
      },
    ],
  )
  equal(run.failures, [])
})
