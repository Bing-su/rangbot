open EncounterScenario

let registration = registration("dt-dungeon-the-underkeep")
let enter = language => start(registration, "the-underkeep", "4F2", language)
let verify = (title, run) => check("the-underkeep", title, run)
let verifyAsync = (title, run) => checkAsync("the-underkeep", title, run)

let mapEffect = location => `257 101:800375A9:00020001:${location}:00:0000`
let vanishingClone: Input.actor = {id: "40000001", name: "Soldier S0"}
let cleavingClone = "40000002"
let tether = `Tether 23:${vanishingClone.id}:Soldier S0:${cleavingClone}:Soldier S0:0000:0000:0147:0000:0000:0000`
[
  ("1433", "gargant", "almighty-racket-10196", 4600.0),
  ("1435", "soldier", "thunderous-slash-20193", 4300.0),
  ("1436", "valia", "coordinate-march-30213", 6300.0),
]->Array.forEach(((seal, boss, row, remainingMs)) =>
  verify(`recovers arena ${seal} at the seal and stops on unseal`, () => {
    let run = enter(None)
    let recovered = run.log(16000.0, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`)
    equal(observedPhase(recovered), Some(boss ++ "/arena"))
    equal(remaining(run, "/" ++ row), Some(remainingMs))
    run.log(17000.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
    equal(run.upcoming(), [])
  })
)

verify("uses the two distinct turret locations received before the 500 ms deadline", () => {
  let run = enter(None)
  run.log(1000.0, mapEffect("21"))->ignore
  run.log(1100.0, Input.cast("A64C", vanishingClone, None, None))->ignore
  run.log(1200.0, mapEffect("21"))->ignore
  run.log(1300.0, mapEffect("23"))->ignore
  equal(run.tick(1599.0).alerts, [])
  partial(
    run.tick(1600.0).alerts,
    [{"messageKey": "spreadQuadrant", "values": {"direction": "SW"}, "dueMs": 1600.0}],
  )
  run.log(2000.0, Input.cast("A64C", vanishingClone, None, None))->ignore
  partial(run.tick(2500.0).alerts, [{"messageKey": "global.spread", "dueMs": 2500.0}])
})

[("A89B", "E"), ("A89C", "W")]->Array.forEach(((skill, direction)) =>
  verify(`looks up only the tethered clone for Sector Bisector ${skill}`, () => {
    let run = enter(None)
    run.log(1000.0, tether)->ignore
    let pending = run.log(1100.0, Input.action(skill, vanishingClone, None))
    equal(pending.alerts, [])
    let request = run.request(Some(pending))
    partial(request, {"actorIds": [cleavingClone], "required": ["heading"]})
    let heading = PositionQuery.Positions({
      positions: [
        {
          actorId: cleavingClone,
          sampledAtMs: 1150.0,
          x: 100.0,
          y: 100.0,
          heading: Math.Constants.pi,
        },
      ],
    })
    let reply = run.reply(1200.0, request, heading)
    partial(reply.alerts, [{"messageKey": "safeHalf", "values": {"direction": direction}}])
    let repeatedWithoutTether = run.log(9200.0, Input.action(skill, vanishingClone, None))
    equal(repeatedWithoutTether.alerts, [])
    equal(repeatedWithoutTether.positionRequests, [])
    let retry = enter(None)
    retry.log(1000.0, tether)->ignore
    let prior = retry.log(1100.0, Input.action(skill, vanishingClone, None))
    let previousRequest = retry.request(Some(prior))
    retry.log(1170.0, "SystemLogMessage 29:80000001:7DC:0:1435:F")->ignore
    equal(retry.reply(1200.0, previousRequest, heading).alerts, [])
  })
)

[
  (
    "en",
    "Valia Pira",
    ["19", "10", "0E"],
    "laser",
    "Inner Southeast => Inner Northeast (after wall laser)",
  ),
  (
    "ko",
    "발리아 피라",
    ["18", "11", "16"],
    "orb",
    "안쪽 북동쪽 => 안쪽 남동쪽 (구슬 폭발 이후)",
  ),
]->Array.forEach(((language, name, orbs, move, expected)) =>
  verifyAsync(
    `localizes the march route and moves only on the selected ${language} resolution`,
    async () => {
      let run = enter(Some(language))
      let boss: Input.actor = {id: "40000001", name}
      run.log(1000.0, Input.cast("A611", boss, None, None))->ignore
      orbs->Array.forEachWithIndex(
        (orb, ordinal) => {
          let index = Int.toFloat(ordinal)
          run.log(1100.0 +. index, mapEffect(orb))->ignore
        },
      )
      orbs->Array.get(0)->Option.forEach(duplicate => run.log(1200.0, mapEffect(duplicate))->ignore)
      equal(run.tick(1499.0).alerts, [])
      let warning = run.tick(1500.0).alerts->Array.get(0)
      partial(
        warning->Option.getOrThrow,
        {"messageKey": "marchRouteThenMove", "dueMs": 1500.0, "durationMs": 9000.0},
      )
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translated(i18n, "marchRouteThenMove", alertValues(warning)), Some(expected))
      let laser = Input.action(
        "A87A",
        {id: "40000002", name: language == "ko" ? "발리아 포탑" : "Coordinate Turret"},
        None,
      )
      let orb = Input.action(
        "A6F1",
        {id: "40000003", name: language == "ko" ? "발리아 비트" : "Coordinate Bit"},
        None,
      )
      let selected = move == "laser" ? laser : orb
      equal(run.log(1600.0, move == "laser" ? orb : laser).alerts, [])
      partial(run.log(1700.0, selected).alerts, [{"messageKey": "global.move", "dueMs": 1700.0}])
      equal(run.log(1800.0, selected).alerts, [])
    },
  )
)

verify("clears an obsolete move cue when a subsequent march has an unknown pattern", () => {
  let run = enter(None)
  let march = Input.cast("A611", {id: "40000001", name: "Valia Pira"}, None, None)
  run.log(1000.0, mapEffect("0E"))->ignore
  run.log(1000.0, mapEffect("10"))->ignore
  run.log(1000.0, mapEffect("19"))->ignore
  run.log(1100.0, march)->ignore
  partial(run.tick(1600.0).alerts, [{"messageKey": "marchRouteThenMove"}])
  run.log(1700.0, mapEffect("0D"))->ignore
  run.log(1800.0, mapEffect("10"))->ignore
  run.log(1900.0, march)->ignore
  partial(run.tick(2400.0).alerts, [{"messageKey": "global.dirUnknown"}])
  equal(
    run.log(2500.0, Input.action("A87A", {id: "40000002", name: "Coordinate Turret"}, None)).alerts,
    [],
  )
})

verify("uses a fresh observed heading for Sector Bisector without a query", () => {
  let run = enter(None)
  run.log(900.0, "261 105:Add:40000002:PosX:100:PosY:100:PosZ:0:Heading:3.14159")->ignore
  run.log(1000.0, tether)->ignore
  let aoe = Input.action("A89B", vanishingClone, None)->String.replaceRegExp(/^21\|/, "22|")
  let hit = run.log(1100.0, aoe)
  equal(hit.positionRequests, [])
  partial(hit.alerts, [{"messageKey": "safeHalf", "values": {"direction": "E"}, "dueMs": 1100.0}])
})

[
  ("16,1A", "SE", "NE", None),
  ("0E,17", "NW", "NE", None),
  ("15,16", "NW", "NE", None),
  ("13,15", "SW", "NW", None),
  ("12,14,15", "SE", "NE", Some("orb")),
  ("0D,1A,1C", "NE", "SE", Some("laser")),
]->Array.forEach(((locations, first, second, move)) =>
  verify(`recognizes the observed march route ${locations}`, () => {
    let run = enter(None)
    locations
    ->String.split(",")
    ->Array.forEach(
      location => {
        run.log(1000.0, mapEffect(location))->ignore
      },
    )
    run.log(1100.0, Input.cast("A611", {id: "40000001", name: "Valia Pira"}, None, None))->ignore
    let alerts = run.tick(1600.0).alerts
    switch move {
    | None =>
      partial(
        alerts,
        [
          {
            "messageKey": "marchRoute",
            "dueMs": 1600.0,
            "values": {"first": first, "second": second},
          },
        ],
      )
    | Some(move) =>
      partial(
        alerts,
        [
          {
            "messageKey": "marchRouteThenMove",
            "dueMs": 1600.0,
            "values": {"first": first, "second": second, "move": move},
          },
        ],
      )
    }
  })
)

verify("a fresh Soldier opening drops both Ordered Fire and the previous turret layout", () => {
  let run = enter(None)
  let cast = Input.cast("A64C", vanishingClone, None, None)
  run.log(1000.0, cast)->ignore
  run.log(1100.0, mapEffect("21"))->ignore
  run.log(1200.0, mapEffect("23"))->ignore
  run.log(1300.0, "SystemLogMessage 29:80000001:7DC:0:1435:F")->ignore
  equal(run.tick(1500.0).alerts, [])
  run.log(2100.0, cast)->ignore
  partial(run.tick(2600.0).alerts, [{"messageKey": "global.spread"}])
})
