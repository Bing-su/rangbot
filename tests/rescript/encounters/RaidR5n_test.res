open EncounterTimelineScenario
let entry = registration("dt-raid-r5n")
let registration = entry
let playerId = "10FF0001"
let boss: Input.actor = {id: "40000001", name: "Dancing Green"}
let driver = (~logLanguage="en", ()) => {
  let run = createDriver(registration, "r5n", Some(logLanguage), None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4E8"}))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": playerId,
      "playerName": "Player",
      "job": 24.0,
    }),
  )->ignore
  run
}
let marker = id => `TargetIcon 1B:${id}:Same Name:0000:0000:01D7:0000:0000:0000`
check("r5n", "discards an incomplete Deep Cut pair on wipe", () => {
  let run = driver()
  equal(run.log(100.0, marker(playerId)).alerts, [])
  run.log(200.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
  equal(run.log(300.0, marker("10FF0002")).alerts, [])
  partial(
    run.log(400.0, marker("10FF0003")).alerts,
    [{"messageKey": "global.avoidTankCleave", "severity": "info", "dueMs": 400.0}],
  )
})

[
  ("A6C9", "west"),
  ("A6CA", "east"),
  ("A6FF", "global.stackOnYou"),
  ("A6F9", "global.aoe"),
  ("A6C8", "global.aoe"),
  ("A702", "global.spread"),
]->Array.forEach(((id, messageKey)) =>
  check("r5n", `warns immediately for ${id} with the localized boss name`, () => {
    let run = driver(~logLanguage="ko", ())
    let cast = Input.cast(
      id,
      {...boss, name: "댄싱 그린"},
      Some({id: playerId, name: "Player"}),
      None,
    )
    partial(run.log(100.0, cast).alerts, [{"messageKey": messageKey, "dueMs": 100.0}])
  })
)

check(
  "r5n",
  "suppresses the second Eighth Beats cast only within the shared five-second window",
  () => {
    let run = driver()
    equal(run.log(100.0, Input.cast("A702", boss, None, None)).alerts->Array.length, 1)
    equal(run.log(200.0, Input.cast("A703", boss, None, None)).alerts, [])
    partial(
      run.log(5100.0, Input.cast("A703", boss, None, None)).alerts,
      [{"messageKey": "global.spread", "dueMs": 5100.0}],
    )
  },
)

check("r5n", "consumes each Deep Cut pair and identifies the local target by actor ID", () => {
  let run = driver()
  equal(run.log(100.0, marker("10FF0002")).alerts, [])
  partial(
    run.log(200.0, marker(playerId)).alerts,
    [{"messageKey": "global.tankCleaveOnYou", "severity": "info", "dueMs": 200.0}],
  )
  equal(run.log(300.0, marker("10FF0002")).alerts, [])
  partial(
    run.log(400.0, marker("10FF0003")).alerts,
    [{"messageKey": "global.avoidTankCleave", "severity": "info", "dueMs": 400.0}],
  )
})
