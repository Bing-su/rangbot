open VampFataleSavageFixture
open VampFataleSavageCoffins
[
  ("B377", "global.rightThenLeft"),
  ("B37B", "global.leftThenRight"),
  ("B379", "halfMoonBig"),
  ("B37D", "halfMoonBig"),
]->Array.forEach(((id, messageKey)) =>
  check("r9s-half-moon", `handles ${id} without two collected coffin lanes`, () => {
    let test = driver()
    test.log(100.0, extraCast(id, ()))->ignore
    equal(test.tick(399.0).alerts, [])
    partial(
      test.tick(400.0).alerts,
      [{"messageKey": messageKey, "severity": "alert", "dueMs": 400.0}],
    )
  })
)

["B368", "B369", "B36A"]->Array.forEach(id =>
  check("r9s-half-moon", `collects exactly two ${id} casts before suppression starts`, () => {
    let test = driver()
    test.log(100.0, extraCast(id, ~x=90.0, ()))->ignore
    test.log(101.0, extraCast(id, ~x=105.0, ()))->ignore
    test.log(102.0, extraCast(id, ~x=97.0, ()))->ignore
    test.log(200.0, extraCast("B377", ~x=100.0, ~y=100.0, ~heading=CompassGeometry.pi, ()))->ignore
    let result = test.tick(500.0)
    partial(
      result.alerts,
      [
        {
          "messageKey": "halfMoonCombined",
          "values": {"first": "S", "second": "N", "coffin1": "inside", "coffin2": "outside"},
        },
      ],
    )
    partial(result.sharedState, {"coffins": []})
  })
)

["B377", "B379"]->Array.forEach(id =>
  check("r9s-half-moon", `consumes incomplete coffin evidence after ${id}`, () => {
    let test = driver()
    test.log(100.0, extraCast("B368", ~x=90.0, ()))->ignore
    test.log(200.0, extraCast(id, ()))->ignore
    partial(test.tick(500.0).sharedState, {"coffins": []})
    test.log(10000.0, extraCast("B368", ~x=110.0, ()))->ignore
    test.log(10100.0, extraCast("B377", ()))->ignore
    equal(test.tick(10399.0).alerts, [])
    partial(
      test.tick(10400.0).alerts,
      [{"messageKey": "global.rightThenLeft", "severity": "alert", "dueMs": 10400.0}],
    )
    test.log(20000.0, extraCast("B368", ~x=97.0, ()))->ignore
    test.log(20001.0, extraCast("B368", ~x=102.0, ()))->ignore
    test.log(20100.0, extraCast("B377", ()))->ignore
    partial(
      test.tick(20400.0).alerts,
      [
        {
          "messageKey": "halfMoonCombined",
          "dueMs": 20400.0,
          "values": {"first": "N", "second": "S", "coffin1": "outside", "coffin2": "inside"},
        },
      ],
    )
    equal(test.failures, [])
  })
)

[
  (94.9, "outerWest"),
  (95.0, "innerWest"),
  (99.9, "innerWest"),
  (100.0, "innerEast"),
  (104.9, "innerEast"),
  (105.0, "outerEast"),
]->Array.forEach(((x, lane)) =>
  check("r9s-half-moon", `uses the source coffin lane boundary at x=${Driver.text(x)}`, () => {
    partial(driver().log(100.0, extraCast("B368", ~x, ())).sharedState, {"coffins": [lane]})
  })
)

let coffinPairs = [
  (90.0, 97.0, ["innerEast", "innerWest"], ["unknown", "unknown"], ["innerEast", "innerWest"]),
  (90.0, 102.0, ["innerWest", "innerEast"], ["inside", "inside"], ["outside", "outside"]),
  (90.0, 110.0, ["inside", "outside"], ["inside", "outside"], ["inside", "outside"]),
  (97.0, 102.0, ["outside", "inside"], ["outside", "inside"], ["outside", "inside"]),
  (97.0, 110.0, ["innerEast", "innerWest"], ["outside", "outside"], ["inside", "inside"]),
  (102.0, 110.0, ["innerWest", "innerEast"], ["innerWest", "innerEast"], ["unknown", "unknown"]),
]
let combinations =
  coffinPairs->Array.flatMap(((firstX, secondX, northSouth, westEast, eastWest)) =>
    [
      (0.0, "N", "S", northSouth),
      (CompassGeometry.pi, "S", "N", northSouth),
      (CompassGeometry.pi /. 2.0, "W", "E", westEast),
      (-.CompassGeometry.pi /. 2.0, "E", "W", eastWest),
    ]->Array.map(((heading, first, second, safe)) => (
      firstX,
      secondX,
      heading,
      first,
      second,
      safe,
    ))
  )
let lane = (x): VampFataleSavageState.coffinLane =>
  if x == 90.0 {
    OuterWest
  } else if x == 97.0 {
    InnerWest
  } else if x == 102.0 {
    InnerEast
  } else {
    OuterEast
  }
combinations->Array.forEach(((firstX, secondX, heading, first, second, safe)) =>
  check(
    "r9s-half-moon",
    `resolves lanes ${Driver.text(firstX)}/${Driver.text(secondX)} towards ${first} then ${second}`,
    () =>
      equal(
        resolveCoffinLanes(heading, [lane(firstX), lane(secondX)]),
        Some({
          "first": first,
          "second": second,
          "coffin1": EncounterScenario.at(safe, 0),
          "coffin2": EncounterScenario.at(safe, 1),
        }),
      ),
  )
)

[
  (
    "B377",
    "halfMoonCombined",
    (90.0, 97.0),
    0.0,
    {"first": "N", "second": "S", "coffin1": "innerEast", "coffin2": "innerWest"},
  ),
  (
    "B379",
    "halfMoonCombinedBig",
    (90.0, 102.0),
    CompassGeometry.pi,
    {"first": "S", "second": "N", "coffin1": "innerWest", "coffin2": "innerEast"},
  ),
  (
    "B37B",
    "halfMoonCombined",
    (97.0, 110.0),
    CompassGeometry.pi /. 2.0,
    {"first": "W", "second": "E", "coffin1": "outside", "coffin2": "outside"},
  ),
  (
    "B37D",
    "halfMoonCombinedBig",
    (102.0, 110.0),
    -.CompassGeometry.pi /. 2.0,
    {"first": "E", "second": "W", "coffin1": "unknown", "coffin2": "unknown"},
  ),
]->Array.forEach(((id, messageKey, (firstX, secondX), heading, values)) =>
  check(
    "r9s-half-moon",
    `delivers and consumes the combined instruction for ${Driver.text(id)}`,
    () => {
      let test = driver()
      test.log(100.0, extraCast("B368", ~x=firstX, ()))->ignore
      test.log(101.0, extraCast("B368", ~x=secondX, ()))->ignore
      test.log(200.0, extraCast(id, ~x=100.0, ~y=100.0, ~heading, ()))->ignore
      equal(test.tick(499.0).alerts, [])
      let result = test.tick(500.0)
      partial(result.alerts, [{"messageKey": messageKey, "dueMs": 500.0, "values": values}])
      partial(result.sharedState, {"coffins": []})
      equal(result.contentFailures, [])
    },
  )
)

check(
  "r9s-half-moon",
  "does not turn an empty coffin candidate set into a false inside instruction",
  () => {
    let test = driver()
    test.log(100.0, extraCast("B368", ~x=90.0, ()))->ignore
    test.log(101.0, extraCast("B368", ~x=97.0, ()))->ignore
    test.log(
      200.0,
      extraCast("B377", ~x=100.0, ~y=100.0, ~heading=CompassGeometry.pi /. 2.0, ()),
    )->ignore
    partial(
      test.tick(500.0).alerts,
      [{"values": {"first": "W", "second": "E", "coffin1": "unknown"}}],
    )
  },
)
