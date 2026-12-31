open TyrantSavageFixture
let portals = [
  {"x": 131.0, "y": 85.0, "stretch": "SW", "destination": "west"},
  {"x": 131.0, "y": 115.0, "stretch": "NW", "destination": "west"},
  {"x": 69.0, "y": 85.0, "stretch": "SE", "destination": "east"},
  {"x": 69.0, "y": 115.0, "stretch": "NE", "destination": "east"},
]
let collect = (test: Driver.driver, personal) => {
  test.log(
    300.0,
    tether(~source="40000010", ~target=personal ? "10FF0001" : "10FF0005", ()),
  )->ignore
  for roundIndex in 2 to 4 {
    let index = Int.toFloat(roundIndex)
    test.log(
      300.0 +. index,
      tether(~source=`4000001${Driver.text(index)}`, ~target=`10FF000${Driver.text(index)}`, ()),
    )->ignore
  }
}
["B442", "B448"]->Array.forEach(boundary =>
  check("r11s-arena-split", `cancels a pending fire-breath call after ${boundary}`, () => {
    let test = driver()
    test.log(100.0, cast("B43F", ()))->ignore
    test.log(200.0, mapEffect("16"))->ignore
    let pending = test.log(300.0, marker("00F4", ()))
    let request = EncounterScenario.at(pending.positionRequests, 0)
    test.log(350.0, action(boundary))->ignore
    test.log(360.0, mapEffect("17"))->ignore
    let result = test.next(
      Driver.wire({
        "kind": "positionQueryResult",
        "elapsedMs": 400.0,
        "requestId": request.requestId,
        "result": {
          "kind": "positions",
          "positions": [{"actorId": "10FF0001", "sampledAtMs": 400.0, "x": 70.0, "y": 100.0}],
        },
      }),
    )
    equal(result.alertChanges, [])
    equal(result.contentFailures, [])
  })
)

check(
  "r11s-arena-split",
  "cancels old stretch work at reset but preserves new work on a suppressed duplicate",
  () => {
    let test = driver()
    test.log(100.0, cast("B43F", ()))->ignore
    test.log(200.0, position("40000010", 131.0, 85.0, ()))->ignore
    test.log(300.0, tether())->ignore
    test.log(350.0, action("B442"))->ignore
    let old = test.tick(400.0)
    equal(old.alerts, [])
    partial(old.sharedState, {"stretch": Null.null, "calledTether": false})
    test.log(500.0, tether())->ignore
    test.log(550.0, action("B442"))->ignore
    partial(
      test.tick(600.0).alerts,
      [{"messageKey": "tetherDirectionLater", "dueMs": 600.0, "values": {"direction": "SW"}}],
    )
  },
)

portals->Array.forEach(portal => {
  let x = portal["x"]
  let y = portal["y"]
  let stretch = portal["stretch"]
  let destination = portal["destination"]
  check(
    "r11s-arena-split",
    `stretches from portal ${Driver.text(x)}/${Driver.text(
        y,
      )} and chooses a tower using current platform`,
    () => {
      [70.0, 130.0]->Array.forEach(
        playerX => {
          let test = driver()
          test.log(100.0, cast("B43F", ()))->ignore
          test.log(200.0, position("40000010", x, y, ()))->ignore
          collect(test, true)->ignore
          partial(
            test.tick(400.0).alerts,
            [{"messageKey": "tetherDirectionLater", "values": {"direction": stretch}}],
          )
          test.log(1000.0, cast("B444", ~seconds=10.0, ()))->ignore
          equal(test.tick(4999.0).positionRequests, [])
          partial(
            test.tick(5000.0),
            {"positionRequests": [{"actorIds": ["10FF0001"]}], "alerts": [], "alertChanges": []},
          )
          let same = (playerX < 100.0 ? "west" : "east") == destination
          let across = destination == "east" ? "eastTowers" : "westTowers"
          let messageKey = same ? "sameTowers" : across
          let resolved = reply(test, 5800.0, ~x=playerX, ())
          equal(resolved.alerts, [])
          partial(
            resolved.alertChanges,
            [
              {
                "kind": "upsert",
                "operation": "emitted",
                "alert": {
                  "messageKey": messageKey,
                  "speechKey": `${Driver.text(messageKey)}Speech`,
                  "dueMs": 5800.0,
                  "durationMs": 6000.0,
                },
              },
            ],
          )
        },
      )
    },
  )
})

[
  ("16", 70.0, "Front"),
  ("16", 130.0, "Back"),
  ("17", 70.0, "Back"),
  ("17", 130.0, "Front"),
]->Array.forEach(((location, playerX, expectedPosition)) =>
  check(
    "r11s-arena-split",
    `guides fire breath and tether puddles to ${Driver.text(position)} at ${Driver.text(
        playerX,
      )} for map ${Driver.text(location)}`,
    () => {
      [false, true]->Array.forEach(
        personal => {
          let test = driver()
          test.log(100.0, cast("B43F", ()))->ignore
          test.log(200.0, position("40000010", 131.0, 85.0, ()))->ignore
          collect(test, personal)->ignore
          test.tick(400.0)->ignore
          test.log(500.0, mapEffect(location))->ignore
          let key = personal ? "tetherPuddles" : "fireBreath"
          let waiting = test.log(
            1000.0,
            marker("00F4", ~target=personal ? "10FF0005" : "10FF0001", ()),
          )
          equal(waiting.alertChanges, [])
          equal(waiting.alerts, [])
          let messageKey = `${Driver.text(key)}${Driver.text(expectedPosition)}`
          let resolved = reply(test, 1800.0, ~x=playerX, ())
          equal(resolved.alerts, [])
          partial(
            resolved.alertChanges,
            [
              {
                "kind": "upsert",
                "operation": "emitted",
                "alert": {
                  "messageKey": messageKey,
                  "speechKey": `${messageKey}Speech`,
                  "dueMs": 1800.0,
                  "durationMs": 6000.0,
                },
              },
            ],
          )
        },
      )
    },
  )
)

check(
  "r11s-arena-split",
  "calls bait later for the four untethered players, then uses same-platform towers",
  () => {
    let test = driver()
    test.log(100.0, cast("B43F", ()))->ignore
    collect(test, false)->ignore
    partial(test.tick(404.0).alerts, [{"messageKey": "fireBreathLater", "severity": "info"}])
    equal(test.log(500.0, tether()).alerts, [])
    test.log(1000.0, cast("B444", ~seconds=10.0, ()))->ignore
    equal(test.tick(4999.0).alerts, [])
    let towers = test.tick(5000.0)
    equal(towers.positionRequests, [])
    partial(
      towers.alertChanges,
      [
        {
          "kind": "upsert",
          "alert": {
            "messageKey": "baitTowers",
            "speechKey": "baitTowersSpeech",
            "dueMs": 5000.0,
            "durationMs": 6000.0,
          },
        },
      ],
    )
    equal(test.tick(6000.0).alerts, [])
  },
)

[(70.0, "sameTowers"), (130.0, "westTowers")]->Array.forEach(((playerX, messageKey)) =>
  check(
    "r11s-arena-split",
    `guides a confirmed personal tether with only one recipient at x=${Driver.text(playerX)}`,
    () => {
      let test = driver()
      test.log(100.0, cast("B43F", ()))->ignore
      test.log(200.0, position("40000010", 131.0, 85.0, ()))->ignore
      test.log(300.0, tether())->ignore
      test.tick(400.0)->ignore
      test.log(1000.0, cast("B444", ~seconds=10.0, ()))->ignore
      test.tick(5000.0)->ignore
      partial(
        reply(test, 5001.0, ~x=playerX, ()).alertChanges,
        [{"kind": "upsert", "alert": {"messageKey": messageKey, "durationMs": 6000.0}}],
      )
    },
  )
)

check(
  "r11s-arena-split",
  "does not infer an untethered assignment from an incomplete recipient list",
  () => {
    let test = driver()
    test.log(100.0, cast("B43F", ()))->ignore
    test.log(300.0, tether(~source="40000010", ~target="10FF0002", ()))->ignore
    test.tick(400.0)->ignore
    test.log(1000.0, cast("B444", ~seconds=10.0, ()))->ignore
    let towers = test.tick(5000.0)
    equal(towers.positionRequests, [])
    partial(
      towers.alertChanges,
      [{"kind": "upsert", "alert": {"messageKey": "knockbackTowers", "dueMs": 5000.0}}],
    )
  },
)

check("r11s-arena-split", "falls back without inventing a platform or Meteorain pattern", () => {
  let test = driver()
  test.log(100.0, cast("B43F", ()))->ignore
  collect(test, true)->ignore
  partial(test.tick(400.0).alerts, [{"messageKey": "tetherLater"}])
  test.log(500.0, cast("B444", ~seconds=10.0, ()))->ignore
  let towers = test.tick(4500.0)
  equal(towers.positionRequests, [])
  partial(
    towers.alertChanges,
    [{"kind": "upsert", "alert": {"messageKey": "knockbackTowers", "dueMs": 4500.0}}],
  )
  partial(
    test.log(5000.0, marker("00F4", ~target="10FF0005", ())),
    {
      "positionRequests": [],
      "alertChanges": [
        {
          "kind": "upsert",
          "alert": {"messageKey": "tetherPuddlesFallback", "dueMs": 5000.0, "durationMs": 6000.0},
        },
      ],
    },
  )
  let breath = driver()
  breath.log(100.0, cast("B43F", ()))->ignore
  partial(
    breath.log(200.0, marker("00F4", ())),
    {
      "positionRequests": [],
      "alertChanges": [
        {
          "kind": "upsert",
          "alert": {"messageKey": "fireBreathFallback", "dueMs": 200.0, "durationMs": 6000.0},
        },
      ],
    },
  )
})

check(
  "r11s-arena-split",
  "does not query a platform when the tether destination is unknown even with a known pattern",
  () => {
    let test = driver()
    test.log(100.0, cast("B43F", ()))->ignore
    collect(test, true)->ignore
    test.tick(400.0)->ignore
    test.log(500.0, mapEffect("16"))->ignore
    partial(
      test.log(1000.0, marker("00F4", ~target="10FF0005", ())),
      {
        "positionRequests": [],
        "alertChanges": [
          {
            "kind": "upsert",
            "alert": {"messageKey": "tetherPuddlesFallback", "dueMs": 1000.0, "durationMs": 6000.0},
          },
        ],
      },
    )
    equal(test.tick(2000.0).alertChanges, [])
  },
)

check(
  "r11s-arena-split",
  "falls back when a personal tower assignment needs an unavailable platform query",
  () => {
    let test = driver()
    test.log(100.0, cast("B43F", ()))->ignore
    test.log(200.0, position("40000010", 131.0, 85.0, ()))->ignore
    collect(test, true)->ignore
    test.tick(400.0)->ignore
    test.log(1000.0, cast("B444", ~seconds=10.0, ()))->ignore
    partial(
      test.tick(5000.0),
      {"positionRequests": [{"actorIds": ["10FF0001"]}], "alertChanges": []},
    )
    partial(
      reply(test, 5001.0, ()).alertChanges,
      [
        {
          "kind": "upsert",
          "alert": {
            "messageKey": "knockbackTowers",
            "speechKey": "knockbackTowers",
            "dueMs": 5001.0,
            "durationMs": 5999.0,
          },
        },
      ],
    )
  },
)

[false, true]->Array.forEach(personal =>
  check(
    "r11s-arena-split",
    `falls back at query timeout and keeps the puddle expiry (tether=${Driver.text(personal)})`,
    () => {
      let test = driver()
      test.log(100.0, cast("B43F", ()))->ignore
      test.log(200.0, position("40000010", 131.0, 85.0, ()))->ignore
      collect(test, personal)->ignore
      test.tick(400.0)->ignore
      test.log(500.0, mapEffect("16"))->ignore
      equal(
        test.log(
          1000.0,
          marker("00F4", ~target=personal ? "10FF0005" : "10FF0001", ()),
        ).alertChanges,
        [],
      )
      let messageKey = personal ? "tetherPuddlesFallback" : "fireBreathFallback"
      partial(
        test.tick(2000.0).alertChanges,
        [
          {
            "kind": "upsert",
            "alert": {
              "messageKey": messageKey,
              "speechKey": messageKey,
              "dueMs": 2000.0,
              "durationMs": 5000.0,
            },
          },
        ],
      )
    },
  )
)

check("r11s-arena-split", "resets the first tether set once and accepts the second set", () => {
  let test = driver()
  test.log(100.0, cast("B43F", ()))->ignore
  test.log(200.0, position("40000010", 131.0, 85.0, ()))->ignore
  test.log(300.0, tether())->ignore
  test.tick(400.0)->ignore
  test.log(500.0, action("B442"))->ignore
  test.log(600.0, position("40000010", 69.0, 115.0, ()))->ignore
  test.log(700.0, tether())->ignore
  partial(test.tick(800.0).alerts, [{"values": {"direction": "NE"}}])
  test.log(900.0, action("B442"))->ignore
  equal(test.log(1000.0, tether()).alerts, [])
})

check(
  "r11s-arena-split",
  "drops queries on source loss and does not reuse them after reset",
  () => {
    let test = driver()
    test.log(100.0, cast("B43F", ()))->ignore
    test.log(150.0, mapEffect("16"))->ignore
    partial(test.log(200.0, marker("00F4", ())).positionRequests, [{"actorIds": ["10FF0001"]}])
    equal(test.next(Driver.wire({"kind": "sourceLost", "elapsedMs": 300.0})).positionRequests, [])
    test.log(400.0, wipe)->ignore
    partial(test.tick(2000.0), {"alerts": [], "alertChanges": []})
  },
)

check("r11s-arena-split", "cancels pending fire-breath guidance on wipe", () => {
  let test = driver()
  test.log(100.0, cast("B43F", ()))->ignore
  test.log(150.0, mapEffect("16"))->ignore
  let waiting = test.log(200.0, marker("00F4", ()))
  equal(waiting.alertChanges, [])
  let request = EncounterScenario.at(waiting.positionRequests, 0)
  equal(test.log(300.0, wipe).alertChanges, [])
  partial(
    test.next(
      Driver.wire({
        "kind": "positionQueryResult",
        "elapsedMs": 400.0,
        "requestId": request.requestId,
        "result": {
          "kind": "positions",
          "positions": [{"actorId": "10FF0001", "sampledAtMs": 400.0, "x": 70.0, "y": 100.0}],
        },
      }),
    ),
    {"alerts": [], "alertChanges": []},
  )
})

check("r11s-arena-split", "computes domination safe spots once from orthogonal explosions", () => {
  let test = driver()
  test.log(100.0, extraCast("B7BC", 80.0, 100.0, ~heading=0.0, ()))->ignore
  test.log(200.0, extraCast("B7BC", 100.0, 80.0, ~heading=Math.Constants.pi /. 2.0, ()))->ignore
  partial(
    test.log(300.0, extraCast("B7BC", 100.0, 120.0, ~heading=Math.Constants.pi /. 2.0, ())).alerts,
    [{"messageKey": "danceNorthSouth", "values": {"direction": "E"}}],
  )
  equal(test.log(400.0, extraCast("B7BC", 120.0, 100.0, ~heading=0.0, ())).alerts, [])
})

check("r11s-arena-split", "starts Domination with fresh directions after a wipe", () => {
  let test = driver()
  let west = extraCast("B7BC", 80.0, 100.0, ~heading=0.0, ())
  let east = extraCast("B7BC", 120.0, 100.0, ~heading=0.0, ())
  let north = extraCast("B7BC", 100.0, 80.0, ~heading=Math.Constants.pi /. 2.0, ())
  let south = extraCast("B7BC", 100.0, 120.0, ~heading=Math.Constants.pi /. 2.0, ())
  test.log(100.0, west)->ignore
  test.log(200.0, wipe)->ignore
  test.log(300.0, north)->ignore
  equal(test.log(400.0, south).alerts, [])
  partial(
    test.log(500.0, east).alerts,
    [{"messageKey": "danceNorthSouth", "values": {"direction": "W"}}],
  )
})
