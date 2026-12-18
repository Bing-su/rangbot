open TimelineFixture

@module("#src/content/encounters/06-ew/trials/barbariccia/timeline.kdl?raw")
external barbaricciaKdl: string = "default"
@module("$project/tests/fixtures/cactbot/barbariccia.txt?raw")
external barbaricciaSource: string = "default"
let barbariccia = load("barbariccia", barbaricciaKdl, barbaricciaSource)

@module("#src/content/encounters/06-ew/trials/rubicante/timeline.kdl?raw")
external rubicanteKdl: string = "default"
@module("$project/tests/fixtures/cactbot/rubicante.txt?raw")
external rubicanteSource: string = "default"
let rubicante = load("rubicante", rubicanteKdl, rubicanteSource)

@module("#src/content/encounters/06-ew/trials/golbez/timeline.kdl?raw")
external golbezKdl: string = "default"
@module("$project/tests/fixtures/cactbot/golbez.txt?raw")
external golbezSource: string = "default"
let golbez = load("golbez", golbezKdl, golbezSource)

@module("#src/content/encounters/06-ew/trials/zeromus/timeline.kdl?raw")
external zeromusKdl: string = "default"
@module("$project/tests/fixtures/cactbot/zeromus.txt?raw")
external zeromusSource: string = "default"
let zeromus = load("zeromus", zeromusKdl, zeromusSource)

@module("#src/content/encounters/06-ew/trials/asura/timeline.kdl?raw")
external asuraKdl: string = "default"
@module("$project/tests/fixtures/cactbot/asura.txt?raw")
external asuraSource: string = "default"
let asura = load("asura", asuraKdl, asuraSource)

type step = {id: string, origin: float, finish: float, controlTimes: array<float>}
let step = (id, origin, ~finish=Float.Constants.positiveInfinity, ~controlTimes=[], ()) => {
  id,
  origin,
  finish,
  controlTimes,
}

[
  (
    "Barbariccia",
    barbariccia,
    [
      step("fight/opening", 0.0, ~finish=219500.0, ()),
      step("fight/curling-iron", 219500.0, ~finish=317800.0, ~controlTimes=[219500.0], ()),
      step("fight/rotation", 317800.0, ~controlTimes=[317800.0, 712700.0], ()),
    ],
  ),
  (
    "Rubicante",
    rubicante,
    [
      step("opening/purgation", 0.0, ~finish=1000000.0, ()),
      step("intermission/adds", 1000000.0, ~finish=1986400.0, ~controlTimes=[1000000.0], ()),
      step("final/blazing-rapture", 1986400.0, ~finish=2114500.0, ~controlTimes=[1986400.0], ()),
      step("final/rotation", 2114500.0, ~controlTimes=[2114500.0, 2319300.0], ()),
    ],
  ),
  (
    "Golbez",
    golbez,
    [
      step("fight/opening", 0.0, ~finish=340100.0, ()),
      step("fight/rotation", 340100.0, ~controlTimes=[340100.0, 522000.0], ()),
    ],
  ),
  (
    "Zeromus",
    zeromus,
    [
      step("opening/nox", 0.0, ~finish=335100.0, ()),
      step("opening/rotation", 335100.0, ~finish=460900.0, ~controlTimes=[335100.0], ()),
      step("final/rend-the-rift", 1000000.0, ~finish=1023300.0, ~controlTimes=[1000000.0], ()),
      step("final/nostalgia", 1023300.0, ~finish=1082100.0, ~controlTimes=[1023300.0], ()),
    ],
  ),
  (
    "Asura",
    asura,
    [
      step("fight/opening", 0.0, ~finish=238400.0, ()),
      step("fight/rotation", 238400.0, ~controlTimes=[238400.0, 461900.0], ()),
    ],
  ),
]->Array.forEach(((name, fixture, steps)) => {
  Vitest.verify(`preserves ${name} source rows on the corresponding step clock`, () => {
    requireSource(fixture)
    equal(phases(fixture)->Array.map(phase => phase.id), steps->Array.map(step => step.id))
    let events = withoutWipe(fixture.rows)
    steps->Array.forEach(
      ({id, origin, finish, controlTimes}) => {
        let rows =
          rowsIn(events, origin, finish)->Array.map(
            row => controlTimes->Array.includes(row.atMs) ? {...row, signal: None} : row,
          )
        schedule(fixture, id, origin, rows)
      },
    )
  })
})

let predict = (frame, horizon, id, remaining) =>
  predicted(forecastRows(frame, horizon, 20.0), id, remaining)

Vitest.verify(
  "uses observed Trample to repeat Barbariccia once without taking earlier Trample as a repeat",
  () => {
    let trample = (frame, time) => ability(frame, time, "Barbariccia", "75DA")
    let first = trample(pull(barbariccia), 317800.0)
    let middle = trample(first, 515100.0)
    equal(middle.serial, first.serial)
    let repeat = trample(middle, 714000.0)
    equal(repeat.serial > middle.serial, true)
    predict(repeat, 260.0, "fight/rotation/bold-boulder-3179", 100.0)
  },
)

Vitest.verify(
  "aligns Rubicante to Blazing Rapture and repeats Total Immolation at the same rotation",
  () => {
    let rapture = cast(idle(rubicante), 100.0, "Rubicante", "7CD2")
    predict(rapture, 14000.0, "final/blazing-rapture/blazing-rapture-20000", 13600.0)
    let immolation = (frame, time) => ability(frame, time, "Rubicante", "7CE5")
    let first = immolation(rapture, 128200.0)
    let missing = advance(first, 333100.0)
    equal(missing.serial, first.serial)
    let repeat = immolation(first, 334000.0)
    predict(repeat, 17000.0, "final/rotation/hope-abandon-ye-21297", 15200.0)
  },
)

Vitest.verify(
  "uses observed Binding Cold to realign Golbez and waits on cold start without a unique signal",
  () => {
    let binding = (frame, time) => ability(frame, time, "Golbez", "84B2")
    let initial = idle(golbez)
    equal(binding(initial, 100.0).running, false)
    let rotation = binding(combat(initial, 0.0), 340100.0)
    let repeat = binding(rotation, 525000.0)
    predict(repeat, 14000.0, "fight/rotation/azdaja-s-shadow-3523", 12200.0)
  },
)

Vitest.verify(
  "corrects Rubicante's opening from Inferno only with an established opening clock",
  () => {
    let inferno = (frame, time) => cast(frame, time, "Rubicante", "7CEA")
    let initial = idle(rubicante)
    equal(inferno(initial, 1000.0).running, false)
    let corrected = inferno(combat(initial, 0.0), 9000.0)
    predict(corrected, 6000.0, "opening/purgation/inferno-120", 5000.0)
  },
)

Vitest.verify(
  "forces Zeromus's repeats and allows early Rend the Rift to interrupt phase one",
  () => {
    let rotation = advance(pull(zeromus), 335100.0)
    let oldStep = advance(rotation, 460900.0)
    equal(oldStep.serial > rotation.serial, true)
    let rend = cast(oldStep, 490000.0, "Zeromus", "8B19")
    predict(rend, 7000.0, "final/rend-the-rift/rend-the-rift-10060", 6000.0)
    let nostalgia = advance(rend, 513300.0)
    let repeat = advance(nostalgia, 572100.0)
    equal(repeat.serial > nostalgia.serial, true)
    predict(repeat, 1000.0, "final/nostalgia/bury-1-10241", 800.0)
  },
)

Vitest.verify(
  "forces Divine Awakening on the Asura rotation but does not use it as a cold-start anchor",
  () => {
    let initial = idle(asura)
    equal(ability(initial, 50.0, "Asura", "8C7F").running, false)
    let rotation = advance(combat(initial, 0.0), 238400.0)
    let repeat = advance(rotation, 461900.0)
    equal(repeat.serial > rotation.serial, true)
    predict(
      repeat,
      10000.0,
      "fight/rotation/iconography-pedestal-purge-wheel-of-deincarnation-bladewise-1-2481",
      9700.0,
    )
  },
)
