open TimelineFixture

@module("#src/content/encounters/06-ew/raids/p8n/timeline.kdl?raw")
external p8nKdl: string = "default"
@module("#src/content/encounters/06-ew/raids/p8s/timeline.kdl?raw")
external p8sKdl: string = "default"
@module("#src/content/encounters/06-ew/raids/p10s/timeline.kdl?raw")
external p10sKdl: string = "default"
@module("#src/content/encounters/06-ew/raids/p12s/timeline.kdl?raw")
external p12sKdl: string = "default"
@module("$project/tests/fixtures/cactbot/p8n.txt?raw") external p8nSource: string = "default"
@module("$project/tests/fixtures/cactbot/p8s.txt?raw") external p8sSource: string = "default"
@module("$project/tests/fixtures/cactbot/p10s.txt?raw") external p10sSource: string = "default"
@module("$project/tests/fixtures/cactbot/p12s.txt?raw") external p12sSource: string = "default"
@val @scope("JSON") external json: 'value => string = "stringify"

module NormalReflection = {
  let fixture = load("p8n", p8nKdl, p8nSource)
  let seen = (frame, atMs, id) => ability(frame, atMs, "Hephaistos", id)
  let reflection = "/reflection/"

  let retain = (syncs, id, origin, row: Source.sourceRow) =>
    if row.name->String.endsWith("?") || (id->String.includes(reflection) && row.atMs == origin) {
      false
    } else if row.visible || row.signal->Option.isNone {
      true
    } else {
      let sync = json((row.atMs, row.signal, row.beforeMs, row.afterMs))
      let first = !(syncs->Set.has(sync))
      syncs->Set.add(sync)
      first
    }

  [
    section("first-reflections/opening", 0.0, 163300.0),
    section("first-reflections/opening/reflection/quadruped", 168500.0, 463300.0),
    section("first-reflections/opening/reflection/gorgon", 468500.0, 643700.0),
    section("second-reflections/torches", 643700.0, 806500.0),
    section("second-reflections/torches/reflection/quadruped", 811700.0, 851700.0),
    section("second-reflections/sunforge/reflection/quadruped", 811700.0, 851700.0),
    section("second-reflections/quadruped-first", 851700.0, 1106500.0),
    section("second-reflections/torches/reflection/gorgon", 1111700.0, 1135600.0),
    section("second-reflections/sunforge/reflection/gorgon", 1111700.0, 1135600.0),
    section("second-reflections/gorgon-first", 1135600.0, 1317900.0),
    section("second-reflections/sunforge", 1317900.0, Float.Constants.positiveInfinity),
  ]->Array.forEach(({id, origin, end}) =>
    Vitest.verify("P8N preserves the local clock for " ++ id, () => {
      requireSource(fixture)
      let syncs = Set.make()
      let rows =
        rowsIn(fixture.rows, origin, end)
        ->withoutWipe
        ->Array.filter(retain(syncs, id, origin, _))
        ->withoutTransition(origin)
      schedule(fixture, id, origin, rows)
    })
  )

  let expectedChoices = frame => {
    let prediction = project(frame, 100000.0, 100.0)
    let phaseId = frame.TimelineState.phaseId->Option.getOrThrow
    equal(prediction.rows->Array.some(row => row.eventId->String.includes(reflection)), false)
    equal(
      prediction.alternatives->Array.map(option => option.optionId),
      [phaseId ++ reflection ++ "quadruped", phaseId ++ reflection ++ "gorgon"],
    )
    let head = index =>
      prediction.alternatives
      ->Array.get(index)
      ->Option.flatMap(option => option.rows->Array.get(0))
      ->Option.map(row => row.eventId)
      ->Option.getOr("")
    equal(head(0)->String.includes("quadrupedal-crush"), true)
    equal(head(1)->String.includes("into-the-shadows"), true)
    equal(
      prediction.alternatives->Array.some(option =>
        option.rows->Array.some(row => row.route == TimelineState.UnresolvedRoute)
      ),
      true,
    )
  }

  let option = id => id == "794B" ? "quadruped" : "gorgon"
  [
    ("794B", "794B", 248700.0, 522900.0),
    ("794B", "794C", 248700.0, 522900.0),
    ("794C", "794B", 243700.0, 517900.0),
    ("794C", "794C", 243700.0, 517900.0),
  ]->Array.forEach(((firstId, secondId, torchAt, sunforgeAt)) =>
    Vitest.verify(
      "P8N merges " ++
      firstId ++
      " / " ++
      secondId ++ " through Torches and Sunforge, then repeats",
      () => {
        let start = pull(fixture)
        expectedChoices(start)
        let first = seen(start, 68500.0, firstId)
        equal(first.phaseId, Some("first-reflections/opening" ++ reflection ++ option(firstId)))
        equal(project(first, 12000.0, 10.0).alternatives, [])
        let torches = seen(first, torchAt, "78F7")
        equal(torches.phaseId, Some("second-reflections/torches"))
        forecastRows(torches, 15000.0, 10.0)->predicted(
          "second-reflections/torches/torch-flame-6577",
          14000.0,
        )
        expectedChoices(torches)
        let second = seen(torches, torchAt +. 68000.0, secondId)
        equal(second.phaseId, Some("second-reflections/torches" ++ reflection ++ option(secondId)))
        let sunforge = seen(second, sunforgeAt, "78ED")
        equal(sunforge.phaseId, Some("second-reflections/sunforge"))
        forecastRows(sunforge, 2000.0, 10.0)->predicted(
          "second-reflections/sunforge/scorching-fang-sun-s-pinion-13189",
          1000.0,
        )
        expectedChoices(sunforge)
        let repeat = seen(sunforge, sunforgeAt +. 48100.0, firstId)
        equal(repeat.phaseId, Some("second-reflections/sunforge" ++ reflection ++ option(firstId)))
      },
    )
  )

  Vitest.verify("P8N leaves the reflection order unresolved without a transformation", () => {
    let afterWindow = advance(pull(fixture), 118500.0)
    equal(afterWindow.phaseId, Some("first-reflections/opening"))
    let prediction = project(afterWindow, 30000.0, 10.0)
    equal(prediction.rows, [])
    equal(
      prediction.alternatives->Array.map(option => option.state),
      [TimelineUpcoming.UnresolvedOption, TimelineUpcoming.UnresolvedOption],
    )
  })
}

module SavageReflection = {
  let fixture = load("p8s", p8sKdl, p8sSource)
  let boss = "Hephaistos"
  let reflection = "door/opening/reflection/"
  type route = {id: string, path: string, first: string, remainingMs: float}
  let routes: array<route> = [
    {id: "794B", path: "beast-first", first: "footprint-11703", remainingMs: 6400.0},
    {id: "794C", path: "snake-first", first: "snaking-kick-1712", remainingMs: 7300.0},
  ]

  Vitest.verify(
    "P8S retains both door-boss paths and the final boss schedule between anchors",
    () => {
      requireSource(fixture)
      let events = fixture.rows->withoutJump
      [
        section("door/opening", 0.0, 63900.0),
        section(reflection ++ "snake-first", 163900.0, 600000.0),
        section(reflection ++ "beast-first", 1163900.0, 1600000.0),
        section("final/main", 5000000.0, Float.Constants.positiveInfinity),
      ]->Array.forEach(({id, origin, end}) => {
        let rows = rowsIn(events, origin, end)
        if origin == 0.0 {
          let reflection = switch events->Array.find(
            row => row.atMs == 63900.0 && row.name == "Reforged Reflection",
          ) {
          | Some(reflection) => reflection
          | None => JsError.throwWithMessage("Missing opening reflection forecast")
          }
          rows->Array.push(reflection)
        }
        schedule(fixture, id, origin, rows->withoutEntry(origin))
      })
    },
  )

  routes->Array.forEach(route =>
    Vitest.verify("P8S uses the observed " ++ route.path ++ " branch", () => {
      let opening = ability(idle(fixture), 1000.0, boss, "7947")
      equal(opening.phaseId, Some("door/opening"))
      let branch = ability(opening, 64900.0, boss, route.id)
      equal(branch.phaseId, Some(reflection ++ route.path))
      forecastRows(branch, 10000.0, 10.0)->predicted(
        reflection ++ route.path ++ "/" ++ route.first,
        route.remainingMs,
      )
    })
  )

  Vitest.verify("P8S starts a checkpoint pull from Aioniopyr without showing the door boss", () => {
    let stage = combat(idle(fixture), 1000.0)
    equal(stage.phaseId, Some("stage/pull"))
    let final = cast(stage, 12000.0, boss, "79DF")
    equal(final.phaseId, Some("final/main"))
    forecastRows(final, 10000.0, 10.0)->predicted("final/main/aioniopyr-50160", 5000.0)
  })
  Vitest.verify(
    "P8S ignores late Aioniopyr for opening and joins on the unique Limitless Desolation",
    () => {
      let waiting = idle(fixture)
      equal(cast(waiting, 20000.0, boss, "79DF").phaseId, None)
      let final = ability(waiting, 25000.0, boss, "75ED")
      equal(final.phaseId, Some("final/main"))
      forecastRows(final, 30000.0, 30.0)->predicted("final/main/aioniopyr-52132", 27900.0)
    },
  )
}

module Pandemonium = {
  let fixture = load("p10s", p10sKdl, p10sSource)
  let normalize = (row: Source.sourceRow) =>
    switch row.signal {
    | Some(signal) =>
      switch signal.fields->Dict.get("source") {
      | Some(sources) =>
        let fields = signal.fields->Dict.copy
        fields->Dict.set("source", sources->Array.map(String.replaceAll(_, "\\u00e6", "æ")))
        {...row, signal: Some({...signal, fields})}
      | None => row
      }
    | None => row
    }
  Vitest.verify(
    "P10S preserves source rows and sync windows with literal Unicode combatant names",
    () => {
      requireSource(fixture)
      schedule(fixture, "fight/main", 0.0, fixture.rows->withoutJump->Array.map(normalize))
    },
  )
  Vitest.verify("P10S corrects the clock from the observed Ultima cast", () => {
    let corrected = cast(pull(fixture), 14000.0, "Pandæmonium", "82A5")
    forecastRows(corrected, 6000.0, 10.0)->predicted("fight/main/ultima-141", 5000.0)
  })
}

module Athena = {
  let fixture = load("p12s", p12sKdl, p12sSource)
  let ultima = state =>
    forecastRows(state, 15000.0, 20.0)
    ->Array.find(row => row.eventId->String.endsWith("ultima-1-10121"))
    ->Option.map(row => row.remainingMs)
  Vitest.verify("P12S preserves both source schedules and synchronization windows", () => {
    requireSource(fixture)
    schedule(
      fixture,
      "athena/main",
      0.0,
      rowsIn(fixture.rows->withoutJump, Float.Constants.negativeInfinity, 1000000.0),
    )
    schedule(
      fixture,
      "pallas/main",
      1000000.0,
      rowsIn(fixture.rows, 1000000.0, Float.Constants.positiveInfinity),
    )
  })
  let spawn = ownerId =>
    Dict.fromArray([
      ("npcNameId", "12383"),
      ("name", "Hemitheos"),
      ("job", "00"),
      ("level", "5A"),
      ("ownerId", ownerId),
      ("worldId", "00"),
    ])
  Vitest.verify(
    "P12S enters the Pallas checkpoint only on its exact early spawn or first cast",
    () => {
      let initial = combat(idle(fixture), 100.0)
      let checkpoint = observe(initial, 1500.0, "AddedCombatant", spawn("0000"))
      equal(checkpoint.phaseId, Some("pallas/main"))
      equal(ultima(checkpoint), Some(11600.0))
      equal(observe(initial, 1500.0, "AddedCombatant", spawn("A000")).phaseId, Some("athena/main"))
      equal(observe(initial, 4101.0, "AddedCombatant", spawn("0000")).phaseId, Some("athena/main"))
      let transition = ability(initial, 459000.0, "Athena", "834C")
      equal(transition.phaseId, Some("athena/transition"))
      let pallas = cast(transition, 527400.0, "Pallas Athena", "8682")
      equal(pallas.phaseId, Some("pallas/main"))
      equal(ultima(pallas), Some(5000.0))
    },
  )
}
