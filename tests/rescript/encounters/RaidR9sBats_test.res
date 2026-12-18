open VampFataleSavageFixture
open BlastBeat
[
  (100.0, 94.0, CompassGeometry.pi /. 2.0, "inner", "E"),
  (100.0, 92.0, CompassGeometry.pi /. 2.0, "middle", "E"),
  (106.0, 100.0, 0.0, "inner", "S"),
  (100.0, 106.0, -.CompassGeometry.pi /. 2.0, "inner", "W"),
  (94.0, 100.0, CompassGeometry.pi, "inner", "N"),
  // The clockwise tangent is -pi here. Compare across the heading wrap.
  (94.0, 100.0, 2.0, "inner", "N"),
  (100.0, 94.0, -.CompassGeometry.pi /. 2.0, "inner", "W"),
  (106.0, 100.0, CompassGeometry.pi, "inner", "N"),
  (100.0, 106.0, CompassGeometry.pi /. 2.0, "inner", "E"),
  (94.0, 100.0, 0.0, "inner", "S"),
]->Array.forEach(((x, y, heading, ring, direction)) =>
  check(
    "r9s-bats",
    `projects bat ${Driver.text(x)},${Driver.text(y)} heading ${Driver.text(
        heading,
      )} to ${ring}/${direction}`,
    () => {
      equal(batDestination({x, y, heading}), {"ring": ring, "direction": direction})
    },
  )
)

[84.0, 80.0]->Array.forEach(y =>
  check(
    "r9s-bats",
    `does not calculate an unused outer bat destination at y=${Driver.text(y)}`,
    () => {
      equal(batDestination({x: 100.0, y, heading: CompassGeometry.pi /. 2.0}), None)
    },
  )
)

[position, move]->Array.forEach(placement =>
  check(
    "r9s-bats",
    `uses the latest position and heading from ${Driver.text(
        placement,
      )} without copying it into content state`,
    () => {
      let test = driver()
      let initial = test.log(
        100.0,
        placement("400000a0", 100.0, 94.0, ~heading=CompassGeometry.pi /. 2.0, ()),
      )
      let moved = test.log(200.0, placement("400000A0", 106.0, 100.0, ()))
      equal(moved.sharedState, initial.sharedState)
      partial(
        test.log(300.0, control("400000a0")).sharedState,
        {"bats": {"inner": [{"actorId": "400000A0", "direction": "S"}]}},
      )
    },
  )
)

check(
  "r9s-bats",
  "collects, sorts and retains each ring through the source delay and duration",
  () => {
    let test = driver()
    let placements = [
      ("40000010", 106.0, 100.0, 0.0),
      ("40000011", 100.0, 94.0, CompassGeometry.pi /. 2.0),
      ("40000012", 110.0, 100.0, 0.0),
      ("40000013", 100.0, 90.0, CompassGeometry.pi /. 2.0),
      ("40000014", 100.0, 110.0, -.CompassGeometry.pi /. 2.0),
      ("40000015", 120.0, 100.0, 0.0),
    ]
    placements->Array.forEach(((id, x, y, heading)) => {
      test.log(100.0, position(id, x, y, ~heading, ()))->ignore
    })
    placements->Array.forEach(((id, _, _, _)) => {
      test.log(200.0, control(id))->ignore
    })
    equal(test.tick(4299.0).alerts, [])
    let inner = test.tick(4300.0)
    partial(
      inner.alerts,
      [
        {
          "messageKey": "batsInner",
          "severity": "info",
          "durationMs": 5500.0,
          "values": {"first": "E", "second": "S"},
        },
      ],
    )
    partial(
      inner.sharedState,
      {"bats": {"inner": [{"actorId": "40000010"}, {"actorId": "40000011"}]}},
    )
    partial(
      test.tick(9900.0).alerts,
      [
        {
          "messageKey": "batsMiddle",
          "durationMs": 3400.0,
          "values": {"first": "E", "second": "S", "third": "W"},
        },
      ],
    )
    let outer = test.tick(13400.0)
    partial(outer.alerts, [{"messageKey": "goMiddle", "severity": "alert", "durationMs": 3400.0}])
    equal(outer.sharedState, inner.sharedState)
  },
)

check(
  "r9s-bats",
  "leaves shared state unchanged for outer bat collection and the fixed middle warning",
  () => {
    let test = driver()
    test.log(
      100.0,
      position("40000010", 100.0, 80.0, ~heading=CompassGeometry.pi /. 2.0, ()),
    )->ignore
    let started = test.log(200.0, control("40000010"))
    equal(test.log(300.0, control("40000010")).sharedState, started.sharedState)
    partial(test.tick(4300.0).alerts, [{"messageKey": "batsUncertain"}])
    let middle = test.tick(9900.0)
    partial(middle.alerts, [{"messageKey": "batsUncertain"}])
    equal(test.tick(13399.0).alerts, [])
    let outer = test.tick(13400.0)
    partial(
      outer.alerts,
      [{"messageKey": "goMiddle", "severity": "alert", "dueMs": 13400.0, "durationMs": 3400.0}],
    )
    equal(outer.sharedState, middle.sharedState)
  },
)

check(
  "r9s-bats",
  "uses general guidance when a bat is missing and rejects stale, removed or previous-pull evidence",
  () => {
    ["missing", "stale", "removed", "wipe"]->Array.forEach(scenario => {
      let test = driver()
      if scenario != "missing" {
        test.log(
          100.0,
          position("40000010", 100.0, 94.0, ~heading=CompassGeometry.pi /. 2.0, ()),
        )->ignore
      }
      if scenario == "wipe" {
        test.log(200.0, wipe)->ignore
      } else if scenario == "removed" {
        test.log(
          200.0,
          "RemoveCombatant 04:40000010:Bat:00:64:0000:00::1:1:1:1:0:0:0:0:100:94:0:0",
        )->ignore
      }
      let at = scenario == "stale" ? 30101.0 : 300.0
      let tracked = test.log(at, control("40000010"))
      contains(tracked.ruleTrace, someObject({"reason": "insufficientEvidence"}))
      partial(test.tick(at +. 4100.0).alerts, [{"messageKey": "batsUncertain"}])
    })
  },
)

check(
  "r9s-bats",
  "ignores player movement and unrelated control parameters, and cancels delayed warnings on wipe",
  () => {
    let test = driver()
    equal(test.log(100.0, position("10FF0001", 100.0, 94.0, ())).sharedState, Some(Dict.make()))
    test.log(200.0, control("10FF0001"))->ignore
    test.log(300.0, control("40000010")->String.replace("11D1", "11D2"))->ignore
    equal(test.tick(14000.0).alerts, [])
    test.log(15000.0, control("40000010"))->ignore
    test.log(15100.0, wipe)->ignore
    equal(test.tick(30000.0).alerts, [])
  },
)

check(
  "r9s-bats",
  "deduplicates actor IDs and keeps one pending announcement across a delayed duplicate",
  () => {
    let test = driver()
    test.log(
      100.0,
      position("400000a0", 100.0, 94.0, ~heading=CompassGeometry.pi /. 2.0, ()),
    )->ignore
    test.log(100.0, position("400000b0", 106.0, 100.0, ~heading=0.0, ()))->ignore
    let collected = test.log(200.0, control("400000a0"))
    equal(test.log(300.0, control("400000A0")).sharedState, collected.sharedState)
    test.log(400.0, control("400000b0"))->ignore
    test.log(1500.0, control("400000A0"))->ignore
    partial(
      test.tick(4300.0).alerts,
      [{"messageKey": "batsInner", "values": {"first": "E", "second": "S"}}],
    )
    equal(test.tick(5600.0).alerts, [])
  },
)

["missing", "extra", "conflicting"]->Array.forEach(scenario =>
  check("r9s-bats", `avoids directional guidance for ${scenario} bat observations`, () => {
    let test = driver()
    test.log(
      100.0,
      position("40000010", 100.0, 94.0, ~heading=CompassGeometry.pi /. 2.0, ()),
    )->ignore
    test.log(200.0, control("40000010"))->ignore
    if scenario != "missing" {
      test.log(300.0, position("40000011", 106.0, 100.0, ~heading=0.0, ()))->ignore
      test.log(400.0, control("40000011"))->ignore
    }
    if scenario == "extra" {
      test.log(
        500.0,
        position("40000012", 100.0, 106.0, ~heading=-.CompassGeometry.pi /. 2.0, ()),
      )->ignore
      test.log(600.0, control("40000012"))->ignore
    }
    if scenario == "conflicting" {
      test.log(500.0, position("40000010", 106.0, 100.0, ~heading=0.0, ()))->ignore
      test.log(600.0, control("40000010"))->ignore
      test.log(
        700.0,
        position("40000010", 100.0, 94.0, ~heading=CompassGeometry.pi /. 2.0, ()),
      )->ignore
      test.log(800.0, control("40000010"))->ignore
    }
    let result = test.tick(4300.0)
    partial(result.alerts, [{"messageKey": "batsUncertain", "durationMs": 5500.0}])
    contains(result.ruleTrace, someObject({"reason": "insufficientEvidence"}))
    equal(alertValues(result.alerts->Array.get(0)), None)
    equal(result.contentFailures, [])
  })
)

check("r9s-bats", "does not rearm an already announced ring on a late duplicate", () => {
  let test = driver()
  test.log(100.0, position("40000010", 100.0, 94.0, ~heading=CompassGeometry.pi /. 2.0, ()))->ignore
  test.log(100.0, position("40000011", 106.0, 100.0, ~heading=0.0, ()))->ignore
  test.log(200.0, control("40000010"))->ignore
  test.log(300.0, control("40000011"))->ignore
  partial(test.tick(4300.0).alerts, [{"messageKey": "batsInner"}])
  test.log(4500.0, control("40000010"))->ignore
  equal(test.tick(8600.0).alerts, [])
})

check(
  "r9s-bats",
  "does not count one actor in two rings after conflicting position evidence",
  () => {
    let test = driver()
    test.log(
      100.0,
      position("40000010", 100.0, 94.0, ~heading=CompassGeometry.pi /. 2.0, ()),
    )->ignore
    test.log(200.0, control("40000010"))->ignore
    test.log(
      300.0,
      position("40000010", 100.0, 90.0, ~heading=CompassGeometry.pi /. 2.0, ()),
    )->ignore
    test.log(400.0, control("40000010"))->ignore
    test.log(500.0, position("40000011", 106.0, 100.0, ~heading=0.0, ()))->ignore
    test.log(600.0, control("40000011"))->ignore
    partial(test.tick(4300.0).alerts, [{"messageKey": "batsUncertain"}])
  },
)

check(
  "r9s-bats",
  "starts a fresh collection for the next occurrence even when actor IDs are reused",
  () => {
    let test = driver()
    test.log(
      100.0,
      position("40000010", 100.0, 94.0, ~heading=CompassGeometry.pi /. 2.0, ()),
    )->ignore
    test.log(100.0, position("40000011", 106.0, 100.0, ~heading=0.0, ()))->ignore
    test.log(200.0, control("40000010"))->ignore
    test.log(300.0, control("40000011"))->ignore
    test.tick(16800.0)->ignore
    test.log(
      20000.0,
      position("40000010", 100.0, 94.0, ~heading=-.CompassGeometry.pi /. 2.0, ()),
    )->ignore
    test.log(20000.0, position("40000011", 106.0, 100.0, ~heading=CompassGeometry.pi, ()))->ignore
    test.log(20100.0, control("40000010"))->ignore
    test.log(20200.0, control("40000011"))->ignore
    let result = test.tick(24200.0)
    partial(result.alerts, [{"messageKey": "batsInner", "values": {"first": "N", "second": "W"}}])
    equal(result.contentFailures, [])
  },
)
