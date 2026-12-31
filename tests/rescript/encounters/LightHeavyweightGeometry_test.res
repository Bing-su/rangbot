module F = LightHeavyweightFixture
open F
module Brute = R3sGeometry
module Compass = CompassGeometry
module Wicked = R4nMechanics

check("r3s", "keeps unavailable or central positions unknown", () => {
  equal(Brute.actorDirection(Some(Compass.Blank("")), Some(Compass.Measured(80.0))), None)
  equal(Brute.actorDirection(None, Some(Compass.Measured(80.0))), None)
  let actor = (x, y) => Brute.actorDirection(Some(Compass.Measured(x)), Some(Compass.Measured(y)))
  equal(actor(100.0, 100.0), None)
  equal(actor(100.0, 80.0), Some("N"))
})
["N", "E", "S", "W"]->Array.forEach(direction =>
  check("r3s", "rotates all four tower combos from " ++ direction, () => {
    [
      ("9AE8", 2.0, 6.0, true),
      ("9AE9", 2.0, 2.0, false),
      ("9AEA", 6.0, 2.0, true),
      ("9AEB", 6.0, 6.0, false),
    ]->Array.forEach(
      ((id, first, last, move)) => {
        let expected = [
          Compass.rotate8(direction, first -. 1.0),
          Compass.rotate8(direction, first +. 1.0),
        ]
        let swings = R3sEncounter.lariats.require(id)
        let actual = Brute.towerSafeSpots(direction, swings)->Option.getOrThrow
        equal([actual.firstDir1, actual.firstDir2]->Set.fromArray, expected->Set.fromArray)
        equal(actual.secondDir, Compass.rotate8(direction, last))
        equal(actual.move, move)
      },
    )
  })
)

// Keep the upstream index calculation independent of the encounter's compass geometry.
let sourceSafeSpots = (mine, other, mist): option<Brute.cloneSpots> => {
  let directions = Array.fromInitializer(~length=8, index => index)
  let count = Array.make(~length=8, 0)
  let first = ref(directions)
  for index in 0 to 2 {
    first := first.contents->Array.filter(spot => spot != mod(mine + 3 + index, 8))
  }
  for index in 0 to 4 {
    let hit = mod(other + 6 + index, 8)
    let own = mod(mine + 6 + index, 8)
    first := first.contents->Array.filter(spot => spot != hit)
    count->Array.setUnsafe(hit, count->Array.getUnsafe(hit) + 1)
    count->Array.setUnsafe(own, count->Array.getUnsafe(own) + 1)
  }
  mist->Option.forEach(mist =>
    first := first.contents->Array.filter(spot => spot != mod(mist + 4, 8))
  )
  let last = count->Array.findIndex(hits => hits == 0)
  let compass = index => Compass.directions8->Array.get(index)->Option.getOrThrow
  first.contents->Array.length == 0 || last < 0
    ? None
    : Some({first: first.contents->Array.map(compass), last: compass(mod(last + 4, 8))})
}
check(
  "r3s",
  "matches the source clone calculation for every cardinal pair and mist direction",
  () => {
    let directions = [0, 2, 4, 6]
    let at = index => Compass.directions8->Array.get(index)->Option.getOrThrow
    directions->Array.forEach(mine =>
      directions->Array.forEach(
        other =>
          [None, Some(0), Some(2), Some(4), Some(6)]->Array.forEach(
            mist => {
              let actual = Brute.cloneSafeSpots(
                {id: "mine", cleave: at(mine)},
                {id: "other", cleave: at(other)},
                mist->Option.map(at),
              )
              equal(actual, sourceSafeSpots(mine, other, mist))
            },
          ),
      )
    )
  },
)

let pi = Math.Constants.pi
[(pi, "E", "W"), (pi /. 2.0, "S", "N"), (0.0, "W", "E"), (-.pi /. 2.0, "N", "S")]->Array.forEach(((
  heading,
  left,
  right,
)) =>
  check(
    "r4n",
    "maps heading " ++ Float.toString(heading) ++ " to left/right cleave safe halves",
    () => {
      equal(Wicked.cleaveSafeDirection(heading, "left"), left)
      equal(Wicked.cleaveSafeDirection(heading, "right"), right)
    },
  )
)
check("r4n", "collapses compatible cardinal halves without reordering a mixed sequence", () => {
  [
    (["N", "E", "N"], ["NE"]),
    (["S", "E"], ["SE"]),
    (["S", "W"], ["SW"]),
    (["N", "W"], ["NW"]),
    (["N"], ["N"]),
    (["E", "W", "E"], ["E", "W", "E"]),
  ]->Array.forEach(((points, expected)) => equal(Wicked.collapseCleaves(points), expected))
})
[
  (95.0, 95.0, 105.0, 95.0, "SW", true),
  (95.0, 95.0, 95.0, 105.0, "SW", true),
  (80.0, 80.0, 120.0, 80.0, "N", false),
  (80.0, 80.0, 80.0, 120.0, "N", false),
  (105.0, 95.0, 95.0, 95.0, "SE", true),
  (120.0, 80.0, 80.0, 80.0, "N", false),
]->Array.forEach(((x, y, endX, endY, direction, outToIn)) =>
  check(
    "r4n",
    "preserves source Witch Hunt guidance from (" ++
    Float.toString(x) ++
    "," ++
    Float.toString(y) ++
    ") to (" ++
    Float.toString(endX) ++
    "," ++
    Float.toString(endY) ++ ")",
    () => equal(Wicked.witchHunt({x, y}, {x: endX, y: endY}), Some({Wicked.direction, outToIn})),
  )
)
check("r4n", "rejects a repeated observation instead of choosing a rotation", () =>
  equal(Wicked.witchHunt({x: 80.0, y: 80.0}, {x: 80.0, y: 80.0}), None)
)
