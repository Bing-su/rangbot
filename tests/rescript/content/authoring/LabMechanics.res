open EncounterDefinition
open ObservationLab

let boss = enemy("Sally the Sweeper")
let models = bossCasts(boss, [("9636", "out"), ("9637", "in"), ("9638", "cardinals")])
let finishers = bossCasts(boss, [("9639", false), ("963A", false), ("963B", true), ("963C", true)])
let colors = effects([("DE1", "light"), ("DE2", "dark"), ("DE3", "light"), ("DE4", "dark")])
let pairs = tethers([
  ("00EC", "far"),
  ("00ED", "far"),
  ("00EE", "far"),
  ("00EF", "far"),
  ("00F0", "near"),
  ("00F1", "near"),
])
let marks = effects([("CFB", "dark"), ("B79", "fire")])
let me = "10000001"

let sequence = (state, reverse, (a, second, c)) => {
  let (first, third) = reverse ? (c, a) : (a, c)
  announce(
    "sequence",
    ~state,
    ~options={values: dict{"first": first, "second": second, "third": third}},
  )
}
let partner = (color, (other, distance)) =>
  announce("pair", ~options={values: dict{"color": color, "partner": other, "distance": distance}})
