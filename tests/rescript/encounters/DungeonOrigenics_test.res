open EncounterScenario

let registration = registration("dt-dungeon-origenics")
let enter = language => start(registration, "origenics", "4B8", language)
let verify = (title, run) => check("origenics", title, run)
let verifyAsync = (title, run) => checkAsync("origenics", title, run)

let herpekaris: Input.actor = {id: "40000001", name: "Herpekaris"}
let deceiver: Input.actor = {id: "40000002", name: "Deceiver"}
let ambrose: Input.actor = {id: "40000003", name: "Ambrose the Undeparted"}
let turret = (id, x, y) => `263 107:${id}:8E4A:${Float.toString(x)}:${Float.toString(y)}:0:0`
let cage = (id, name, y) => `StartsCasting 14:${id}:${name}:8E4C:Cage:E0000000::5.00:100:${y}:0:0`
[
  ("139C", "herpekaris", "north-10173", 2300.0),
  ("13A0", "deceiver", "center-20183", 3300.0),
  ("13A2", "ambrose", "center-30173", 2300.0),
]->Array.forEach(((seal, boss, row, remainingMs)) =>
  verify(`recovers arena ${seal} on the seal and closes on unseal`, () => {
    let run = enter(None)
    let recovered = run.log(16000.0, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`)
    equal(observedPhase(recovered), Some(boss ++ "/arena"))
    equal(remaining(run, "/" ++ row), Some(remainingMs))
    run.log(17000.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
    equal(run.upcoming(), [])
  })
)

verify("retains the first sweep, complete sequence, and 7.1-second follow-up", () => {
  let run = enter(None)
  let first = Input.action("8E71", herpekaris, None)->String.replaceRegExp(/^21\|/, "22|")
  partial(
    run.log(1000.0, first).alerts,
    [
      {
        "messageKey": "sideAvoidFront",
        "dueMs": 1000.0,
        "durationMs": 7000.0,
        "values": {"side": "left"},
      },
    ],
  )
  run.log(1100.0, Input.cast("8E71", herpekaris, None, None))->ignore
  run.log(1150.0, Input.cast("8E71", herpekaris, None, None))->ignore
  run.log(1200.0, Input.cast("8E73", herpekaris, None, None))->ignore
  partial(
    run.log(1300.0, Input.cast("8E72", herpekaris, None, None)).alerts,
    [
      {
        "messageKey": "sweepSequence",
        "values": {"first": "left", "second": "frontOrSides", "third": "right"},
      },
    ],
  )
  equal(run.tick(8099.0).alerts, [])
  partial(
    run.tick(8100.0).alerts,
    [
      {
        "messageKey": "sideAvoidRear",
        "dueMs": 8100.0,
        "durationMs": 4500.0,
        "values": {"side": "right"},
      },
    ],
  )
  run.log(14000.0, Input.cast("8EA7", herpekaris, None, None))->ignore
  equal(run.log(14500.0, first).alerts, [])
  let next = Input.action("8E71", herpekaris, None)
  run.log(15000.0, next)->ignore
  equal(run.tick(21600.0).alerts, [])
  partial(run.tick(22100.0).alerts, [{"messageKey": "watchRemainingSweeps"}])
})

verify(
  "uses distinct flickering turret rows and only calls Surge direction with north evidence",
  () => {
    let run = enter(None)
    run.log(1000.0, turret("40000010", -180.0, -157.0))->ignore
    run.log(1100.0, turret("40000011", -180.0, -147.0))->ignore
    run.log(1200.0, turret("40000011", -180.0, -147.0))->ignore
    partial(
      run.log(1300.0, Input.action("8E4A", deceiver, None)).alerts,
      [{"messageKey": "middleNorthLane", "values": {"side": "west"}}],
    )
    let surge = Input.cast("8E0F", deceiver, None, None)
    partial(run.log(2000.0, surge).alerts, [{"messageKey": "knockbackIntoRealTurret"}])
    equal(run.tick(4499.0).alerts, [])
    partial(
      run.tick(4500.0).alerts,
      [{"messageKey": "northLaneKnockbackRight", "dueMs": 4500.0, "durationMs": 6000.0}],
    )
    run.log(6000.0, Input.action("8E0F", deceiver, None))->ignore
    run.log(7000.0, surge)->ignore
    equal(run.tick(9500.0).alerts, [])
  },
)

[
  ("en", "Ambrose The Undeparted", "North => Spread"),
  ("ko", "실험체 앰브로즈", "북쪽 => 산개"),
]->Array.forEach(((language, name, expected)) =>
  verifyAsync(`calls the first cage lane and later spread in ${language}`, async () => {
    let run = enter(Some(language))
    run.log(1000.0, cage("40000010", name, ""))->ignore
    equal(run.log(1100.0, cage("40000011", name, "-13")).alerts, [])
    partial(run.log(1200.0, cage("40000012", name, "13")).alerts, [{"messageKey": "lane.middle"}])
    equal(run.log(1300.0, cage("40000012", name, "13")).alerts, [])
    run.log(5000.0, Input.action("8E4C", {...ambrose, name}, None))->ignore
    run.log(6000.0, cage("40000013", name, "0"))->ignore
    let warning = run.log(6100.0, cage("40000014", name, "13")).alerts->Array.get(0)
    partial(
      warning->Option.getOrThrow,
      {"messageKey": "cagesThenSpread", "values": {"safe": "north"}},
    )
    let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
    equal(translated(i18n, "cagesThenSpread", alertValues(warning)), Some(expected))
  })
)

verify("keeps Electrolance and its first rush on separate delay schedules", () => {
  let run = enter(None)
  let rush = Input.action("982A", {id: "40000004", name: "Electrolance"}, None)
  let lance = Input.action("8E4D", ambrose, None)
  run.log(1000.0, lance)->ignore
  run.log(1100.0, lance)->ignore
  run.log(1700.0, rush)->ignore
  run.log(1900.0, rush)->ignore
  equal(run.tick(5999.0).alerts, [])
  partial(
    run.tick(6000.0).alerts,
    [{"messageKey": "avoidZigzag", "dueMs": 6000.0, "durationMs": 8000.0}],
  )
  equal(run.tick(6100.0).alerts, [])
  partial(run.tick(6200.0).alerts, [{"messageKey": "global.sides", "dueMs": 6200.0}])
  equal(run.tick(6400.0).alerts, [])
})

verify("a fresh arena opening cancels outstanding work from the previous pull", () => {
  let run = enter(None)
  run.log(1000.0, Input.action("982A", {id: "40000004", name: "Electrolance"}, None))->ignore
  run.log(1500.0, "SystemLogMessage 29:80000001:7DC:0:13A2:F")->ignore
  equal(run.tick(5500.0).alerts, [])
})

verify("late Laser Lash targets cannot reopen the lane warning", () => {
  let run = enter(None)
  let (primary, late) = Input.twoTargetRows("8E4A", deceiver, "1234")
  run.log(1000.0, primary)->ignore
  equal(run.log(4000.0, late).alerts, [])
})
