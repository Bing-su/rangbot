open CompassGeometry
let pi = Math.Constants.pi
let equal = LogTest.equal
module Check = LogTest.Check

Vitest.verify("partitions compass directions in clockwise order", () => {
  equal(directions8->Array.filter(isCardinal), cardinals)
  equal(directions8->Array.filter(direction => !isCardinal(direction)), intercardinals)
  equal(cardinals, ["N", "E", "S", "W"])
  equal(intercardinals, ["NE", "SE", "SW", "NW"])
})

Vitest.verify("uses north zero and clockwise bearings independently of log heading", () => {
  equal(bearingRadians({x: 100.0, y: 100.0}, {x: 100.0, y: 100.0}), None)
  [(0.0, -1.0, "N"), (1.0, 0.0, "E"), (0.0, 1.0, "S"), (-1.0, 0.0, "W")]->Array.forEach(((
    x,
    y,
    direction,
  )) => {
    let bearing =
      bearingRadians({x: 0.0, y: 0.0}, {x, y})->Option.getOrThrow(
        ~message="Distinct points require a bearing",
      )
    equal(direction8(bearing), direction)
  })
  equal(
    [pi, pi /. 2.0, 0.0, -.pi /. 2.0]->Array.map(heading =>
      direction8(headingBearingRadians(heading))
    ),
    ["N", "E", "S", "W"],
  )
  equal(distance2d({x: 1.0, y: 2.0}, {x: 4.0, y: 6.0}), 5.0)
})

Vitest.verify("chooses clockwise at every half sector including wrapped turns", () => {
  [(8, directions8, direction8), (16, directions16, direction16)]->Array.forEach(((
    count,
    directions,
    select,
  )) => {
    for sector in 0 to count - 1 {
      [-3.0, -1.0, 0.0, 1.0, 3.0]->Array.forEach(
        turns => {
          let bearing = ((Int.toFloat(sector) +. 0.5) /. Int.toFloat(count) +. turns) *. pi *. 2.0
          equal(Some(select(bearing)), directions->Array.get(mod(sector + 1, count)))
        },
      )
    }
  })
})

Vitest.verify("rounds to the nearest cardinal and breaks exact ties clockwise", () => {
  [(45.0, "N", "E"), (135.0, "E", "S"), (225.0, "S", "W"), (315.0, "W", "N")]->Array.forEach(((
    boundary,
    before,
    after,
  )) => {
    let angle = boundary *. pi /. 180.0
    equal(direction4(angle -. 1e-8), before)
    equal(direction4(angle), after)
    equal(direction4(angle +. 1e-8 -. pi *. 2.0), after)
  })
})

Vitest.verify("rotation is reversible for any whole number of steps", () => {
  let steps = Check.integer({"min": -10000.0, "max": 10000.0})
  Check.verify(
    Check.property(steps, steps => {
      directions8->Array.forEach(
        direction => equal(rotate8(rotate8(direction, steps), -.steps), direction),
      )
      directions16->Array.forEach(
        direction => equal(rotate16(rotate16(direction, steps), -.steps), direction),
      )
    }),
    {"numRuns": 100},
  )
})
