open RedHotSavageFixture
let directions = [
  {"x": 100.0, "y": 80.0, "wave": "N", "cone": "S"},
  {"x": 120.0, "y": 100.0, "wave": "E", "cone": "W"},
  {"x": 100.0, "y": 120.0, "wave": "S", "cone": "N"},
  {"x": 80.0, "y": 100.0, "wave": "W", "cone": "E"},
]
check(
  "r10s-waves",
  "consumes a wave at its final Take-off hit and learns a later wave afresh",
  () => {
    let test = driver()
    test.log(100.0, position("40000010", 100.0, 80.0))->ignore
    test.log(200.0, tether())->ignore
    test.log(1000.0, extraCast(80.0, 100.0))->ignore
    partial(
      test.tick(2000.0).alerts,
      [{"messageKey": "sickSwell", "dueMs": 2000.0, "values": {"wave": "N", "avoid": "W"}}],
    )
    test.log(8000.0, action("B5CE", ()))->ignore
    test.log(10000.0, extraCast(80.0, 100.0))->ignore
    partial(test.tick(11000.0).alerts, [{"messageKey": "swellUnknown", "dueMs": 11000.0}])
    test.log(12000.0, position("40000010", 120.0, 100.0))->ignore
    test.log(12100.0, tether())->ignore
    test.log(13000.0, extraCast(100.0, 80.0))->ignore
    partial(
      test.tick(14000.0).alerts,
      [{"messageKey": "sickSwell", "dueMs": 14000.0, "values": {"wave": "E", "avoid": "N"}}],
    )
    equal(test.failures, [])
  },
)

check(
  "r10s-waves",
  "retains the tether's historical direction through intermediate hits until the final cast",
  () => {
    let test = driver()
    test.log(100.0, position("40000010", 100.0, 80.0))->ignore
    test.log(200.0, tether())->ignore
    test.log(1000.0, action("B5CB", ()))->ignore
    test.log(2000.0, action("B5CD", ()))->ignore
    test.log(3000.0, position("40000010", 120.0, 100.0))->ignore
    test.log(40000.0, extraCast(80.0, 100.0))->ignore
    equal(test.tick(40999.0).alerts, [])
    partial(
      test.tick(41000.0).alerts,
      [{"messageKey": "sickSwell", "dueMs": 41000.0, "values": {"wave": "N", "avoid": "W"}}],
    )
    equal(test.failures, [])
  },
)

[
  ("Deep Blue", ["global.bigAoe"]),
  ("Red Hot", ["global.bigAoe", "waveCone", "sickSwell"]),
]->Array.forEach(((source, keys)) =>
  check("r10s-waves", `only the final hit from ${source} closes pending wave work`, () => {
    let test = driver()
    test.log(10.0, cast("B381", ()))->ignore
    test.log(20.0, position("40000010", 100.0, 80.0))->ignore
    test.log(100.0, tether())->ignore
    test.log(150.0, extraCast(80.0, 100.0))->ignore
    test.log(175.0, action("B5CE", ~source={...red, name: source}, ()))->ignore
    test.tick(200.0)->ignore
    test.tick(1150.0)->ignore
    equal(test.alerts->Array.map(({messageKey}) => messageKey), keys)
    equal(
      test.session.sharedState->Option.flatMap(state => state->Dict.get("waveDirection")),
      Some(source == "Deep Blue" ? "unknown" : "N"),
    )
    equal(test.failures, [])
  })
)

directions->Array.forEach(direction => {
  let x = direction["x"]
  let y = direction["y"]
  let wave = direction["wave"]
  let cone = direction["cone"]
  check("r10s-waves", `uses ${Driver.text(wave)} waves from both position sources`, () => {
    [position("40000010", x, y), combatant("Add", "40000010", x, y)]->Array.forEach(
      placed => {
        let test = driver()
        test.log(100.0, cast("B381", ()))->ignore
        test.log(200.0, tether())->ignore
        test.log(250.0, placed)->ignore
        equal(test.tick(299.0).alerts, [])
        let result = test.tick(300.0)
        partial(
          result.alerts,
          [
            {
              "messageKey": "waveCone",
              "severity": "info",
              "durationMs": 10200.0,
              "values": {"wave": wave, "cone": cone},
            },
          ],
        )
        equal(result.contentFailures, [])
        test.log(400.0, tether())->ignore
        equal(test.tick(500.0).alerts, [])
      },
    )
  })
})

["ActorSetPos", "AddedCombatant"]->Array.forEach(kind =>
  check(
    "r10s-waves",
    `keeps shared state stable on repeated ${kind} while using the latest world position`,
    () => {
      let test = driver()
      test.log(10.0, cast("B381", ()))->ignore
      let first = test.log(
        100.0,
        kind == "ActorSetPos"
          ? position("400000a0", 100.0, 80.0)
          : combatant("Add", "400000a0", 100.0, 80.0),
      )
      let repeated = test.log(
        200.0,
        kind == "ActorSetPos"
          ? position("400000A0", 120.0, 100.0)
          : combatant("Add", "400000A0", 120.0, 100.0),
      )
      equal(repeated.sharedState, first.sharedState)
      test.log(300.0, tether(~targetId="400000A0", ()))->ignore
      partial(
        test.tick(400.0).alerts,
        [{"messageKey": "waveCone", "values": {"wave": "E", "cone": "W"}}],
      )
    },
  )
)

[(120.0, 80.0, "E"), (120.0, 120.0, "S"), (80.0, 120.0, "W"), (80.0, 80.0, "N")]->Array.forEach(((
  x,
  y,
  expected,
)) =>
  check(
    "r10s-waves",
    `rounds intercardinal ${Driver.text(x)}/${Driver.text(y)} to clockwise cardinal ${expected}`,
    () => {
      equal(XtremesWave.waveDirection(x, y), expected)
    },
  )
)

directions->Array.forEach(direction => {
  let x = direction["x"]
  let y = direction["y"]
  let wave = direction["wave"]
  check(
    "r10s-waves",
    `keeps the perpendicular Take-off thresholds for a ${Driver.text(wave)} wave`,
    () => {
      [
        {"coordinate": 94.9, "horizontalAvoid": "N", "verticalAvoid": "W"},
        {"coordinate": 95.0, "horizontalAvoid": "middle", "verticalAvoid": "middle"},
        {"coordinate": 100.0, "horizontalAvoid": "middle", "verticalAvoid": "middle"},
        {"coordinate": 105.0, "horizontalAvoid": "middle", "verticalAvoid": "middle"},
        {"coordinate": 105.1, "horizontalAvoid": "S", "verticalAvoid": "E"},
      ]->Array.forEach(
        sample => {
          let coordinate = sample["coordinate"]
          let horizontalAvoid = sample["horizontalAvoid"]
          let verticalAvoid = sample["verticalAvoid"]
          let test = driver()
          test.log(100.0, position("40000010", x, y))->ignore
          test.log(200.0, tether())->ignore
          test.tick(300.0)->ignore
          let horizontal = wave == "E" || wave == "W"
          test.log(
            400.0,
            extraCast(horizontal ? 100.0 : coordinate, horizontal ? coordinate : 100.0),
          )->ignore
          equal(test.tick(1399.0).alerts, [])
          let avoid = horizontal ? horizontalAvoid : verticalAvoid
          partial(
            test.tick(1400.0).alerts,
            [
              {
                "messageKey": "sickSwell",
                "severity": "alert",
                "dueMs": 1400.0,
                "values": {"wave": wave, "avoid": avoid},
              },
            ],
          )
        },
      )
    },
  )
})

check(
  "r10s-waves",
  "keeps the first snaking hint tied to its own target across overlapping tethers",
  () => {
    let test = driver()
    test.log(10.0, cast("B381", ()))->ignore
    test.log(20.0, position("40000010", 100.0, 80.0))->ignore
    test.log(30.0, position("40000011", 120.0, 100.0))->ignore
    let first = test.log(100.0, tether(~targetId="40000010", ()))
    let second = test.log(150.0, tether(~targetId="40000011", ()))
    equal(
      second.logRuleState->InstanceStore.inspect->Map.size,
      first.logRuleState->InstanceStore.inspect->Map.size,
    )
    let firstWave = test.tick(200.0)
    equal(
      firstWave.sharedState->Option.flatMap(state => state->Dict.get("waveDirection")),
      Some("N"),
    )
    partial(firstWave.alerts, [{"messageKey": "waveCone", "values": {"wave": "N", "cone": "S"}}])
    equal(
      test.tick(250.0).sharedState->Option.flatMap(state => state->Dict.get("waveDirection")),
      Some("E"),
    )
    test.log(300.0, extraCast(100.0, 80.0))->ignore
    partial(
      test.tick(1300.0).alerts,
      [{"messageKey": "sickSwell", "values": {"wave": "E", "avoid": "N"}}],
    )
  },
)

check("r10s-waves", "does not invent a direction at the arena center", () => {
  equal(XtremesWave.waveDirection(100.0, 100.0), None)
  let test = driver()
  test.log(100.0, position("40000010", 100.0, 100.0))->ignore
  test.log(200.0, tether())->ignore
  test.tick(300.0)->ignore
  test.log(400.0, extraCast(80.0, 100.0))->ignore
  let result = test.tick(1400.0)
  partial(result.alerts, [{"messageKey": "swellUnknown"}])
  partial(result.ruleTrace, [{"reason": "insufficientEvidence"}])
})

["missing", "stale", "removed", "previous-pull"]->Array.forEach(kind =>
  check("r10s-waves", `rejects ${kind} position evidence`, () => {
    let test = driver()
    if kind != "missing" {
      test.log(100.0, position("40000010", 100.0, 80.0))->ignore
    }
    if kind == "removed" {
      test.log(150.0, combatant("Remove", "40000010", 100.0, 80.0))->ignore
    }
    if kind == "previous-pull" {
      test.log(150.0, wipe)->ignore
    }
    let at = kind == "stale" ? 30201.0 : 200.0
    test.log(at, tether())->ignore
    partial(test.tick(at +. 100.0).ruleTrace, [{"reason": "insufficientEvidence"}])
    test.log(at +. 200.0, extraCast(80.0, 100.0))->ignore
    partial(test.tick(at +. 1200.0).alerts, [{"messageKey": "swellUnknown"}])
  })
)

check(
  "r10s-waves",
  "withdraws an old wave direction if the new tether has no usable position",
  () => {
    let test = driver()
    test.log(100.0, position("40000010", 100.0, 80.0))->ignore
    test.log(200.0, tether())->ignore
    test.tick(300.0)->ignore
    test.log(400.0, tether(~targetId="40000011", ()))->ignore
    test.tick(500.0)->ignore
    test.log(600.0, extraCast(80.0, 100.0))->ignore
    partial(test.tick(1600.0).alerts, [{"messageKey": "swellUnknown"}])
  },
)

["sourceLost", "zoneExit"]->Array.forEach(kind =>
  check("r10s-waves", `cancels delayed guidance on ${kind}`, () => {
    let test = driver()
    test.log(100.0, cast("B381", ()))->ignore
    test.log(200.0, position("40000010", 100.0, 80.0))->ignore
    test.log(300.0, tether())->ignore
    test.log(350.0, extraCast(80.0, 100.0))->ignore
    if kind == "zoneExit" {
      test.log(375.0, "Territory 01:123:Other")->ignore
    } else {
      test.next(Driver.wire({"kind": kind, "elapsedMs": 375.0}))->ignore
    }
    equal(test.tick(1500.0).alerts, [])
  })
)
