module F = DawntrailTimelineFixture
open F

module R5N = {
  let raid = load("r5n")
  let check = (title, run) => F.check(raid.name, title, run)
  let dance = (frame, atMs, id) => ability(frame, atMs, "Dancing Green", id)
  let timeline = frame => project(frame, 30000.0, 100)
  let nextAssembly = frame => timeline(frame).rows->bySuffix("ensemble-assemble-3896")
  check("preserves the source rows and durations on each authored route", () => {
    requireSource(raid)
    let expected =
      rows(raid)
      ->Array.filter(row => row.visible && row.name != "2-snap Twist/4-snap Twist")
      ->Array.map((row): display => {name: row.name, atMs: row.atMs, durationMs: row.durationMs})
    let offsets = [
      ("fight/opening/", 0.0),
      ("fight/encore/twist/two-snap/", 650000.0),
      ("fight/encore/twist/four-snap/", 750000.0),
      ("fight/encore/", 384300.0),
    ]
    let actual = definitions(raid)->Array.map((event): display => {
      let (_, offset) =
        offsets
        ->Array.find(((prefix, _)) => event.id->String.startsWith(prefix))
        ->Option.getOrThrow(~message="Unexpected R5N timeline row: " ++ event.id)
      {name: event.name, atMs: event.atMs +. offset, durationMs: event.durationMs}
    })
    equal(actual->Array.toSorted((left, right) => Float.compare(left.atMs, right.atMs)), expected)
  })
  [("A6FF", "funky-floor-774", 3100.0), ("A719", "middle-2475", 14200.0)]->Array.forEach(((
    id,
    next,
    delay,
  )) =>
    check("recovers on " ++ id ++ " without a pull-start observation", () => {
      let frame = dance(idle(raid), 10000.0, id)
      equal(frame.phaseId, Some("fight/opening"))
      equal(timeline(frame).rows->bySuffix(next), Some(delay))
    })
  )
  [
    ("A6D0", "two-snap", 1600.0, 595700.0),
    ("A6E1", "four-snap", 1000.0, 595400.0),
  ]->Array.forEach(((id, route, nextHit, deadline)) =>
    check("forecasts the encore after " ++ id ++ " and corrects on its center move", () => {
      let encore = dance(pull(raid), 384300.0, "A6C5")
      let preview = advance(encore, 568000.0)
      equal(timeline(preview).alternatives->Array.length, 2)
      let selected = dance(preview, 569100.0, id)
      let projected = timeline(selected)
      equal(selected.phaseId, Some("fight/encore/twist/" ++ route))
      equal(projected.alternatives, [])
      equal(projected.rows->Array.some(row => row.remainingMs == nextHit), true)
      let waiting = advance(selected, deadline -. 1000.0)
      equal(waiting.phaseId, selected.phaseId)
      equal(nextAssembly(waiting), Some(6300.0))
      let nominal = advance(waiting, deadline)
      equal(nominal.phaseId, Some("fight/encore"))
      equal(nextAssembly(nominal), Some(5300.0))
      let next = dance(nominal, deadline +. 800.0, "A6C5")
      equal(next.phaseId, Some("fight/encore"))
      equal(nextAssembly(next), Some(5300.0))
      equal(dance(next, deadline +. 800.0 +. 184600.0, id).phaseId, selected.phaseId)
    })
  )
}

module R6N = {
  let raid = load("r6n")
  let check = (title, run) => F.check(raid.name, title, run)
  let signal = (frame, atMs, kind, id) => action(frame, atMs, kind, "Sugar Riot", id)
  let schedule = frame => forecast(frame, 30000.0, 40)->projections
  let next = rows =>
    rows
    ->Array.find((row: forecastRow) => row.remainingMs > 0.0)
    ->Option.map(row => row.remainingMs)
  check("preserves every visible source row, duration and synchronization window", () => {
    requireSource(raid)
    compareSource(raid, visibleWithoutJump, event => {
      if event.id->String.startsWith("fight/desert/") {
        122800.0
      } else if event.id->String.startsWith("fight/river/") {
        308100.0
      } else {
        0.0
      }
    })
    equal(
      first(raid).syncs->Array.map(sync => authoredSync(sync.signal, 0.0)),
      rows(raid)->Array.filter(normalSync)->Array.flatMap(sourceSync),
    )
  })
  [("A668", 123500.0, "desert", 20400.0), ("A663", 308100.0, "river", 22100.0)]->Array.forEach(((
    id,
    atMs,
    phase,
    delay,
  )) =>
    check("recovers at " ++ id ++ " with the same future as a full pull", () => {
      let full = signal(pull(raid), atMs, "Ability", id)
      let recovered = signal(idle(raid), atMs, "Ability", id)
      equal(recovered.phaseId, Some("fight/" ++ phase))
      equal(schedule(recovered), schedule(full))
      equal(next(schedule(recovered)), Some(delay))
    })
  )
  check("restarts the river clock on the observed repeat and clears it on wipe", () => {
    let river = pull(raid)->advance(308100.0)
    let repeated = signal(river, 491000.0, "Ability", "A663")
    equal(repeated.phaseId, Some("fight/river"))
    equal(next(schedule(repeated)), Some(22100.0))
    equal(repeated->wipe(492000.0)->schedule, [])
  })
  check("forecasts the river repeat and lets the late desert cast select its source branch", () => {
    let river = pull(raid)->advance(308100.0)
    equal(signal(river, 320000.0, "StartsUsing", "A668").phaseId, Some("fight/river"))
    let approaching = advance(river, 489700.0)
    equal(approaching->forecast(30000.0, 40)->bySuffix("sugarscape-3081"), Some(800.0))
    let repeated = advance(approaching, 490500.0)
    equal(repeated.phaseId, Some("fight/river"))
    equal(next(schedule(repeated)), Some(22100.0))
    equal(signal(repeated, 491000.0, "StartsUsing", "A668").phaseId, Some("fight/river"))
    let desert = signal(river, 489800.0, "StartsUsing", "A668")
    equal(desert.phaseId, Some("fight/desert"))
    equal(
      schedule(desert)->Array.get(0),
      Some({eventId: "fight/desert/sugarscape-1235", remainingMs: 700.0}),
    )
  })
}

module R8N = {
  let raid = load("r8n")
  let check = (title, run) => F.check(raid.name, title, run)
  check("preserves every visible source row, duration and synchronization window", () => {
    requireSource(raid)
    compareSource(raid, visibleWithoutJump, event =>
      event.id->String.startsWith("fight/post-adds/") ? 281700.0 : 0.0
    )
  })
  check("preserves hidden source syncs in both timeline sections", () => {
    let authored = TimelineFixture.phases(raid.timeline)->Array.flatMap(phase => {
      let offset = phase.id == "fight/post-adds" ? 281700.0 : 0.0
      phase.syncs->Array.map(sync => authoredSync(sync.signal, offset))
    })
    equal(
      authored,
      rows(raid)
      ->Array.filter(row => !row.visible && row.jump->Option.isNone)
      ->Array.flatMap(sourceSync),
    )
  })
  [
    ("Ability", "A37C", 156000.0, "tactical-pack-1560", 0.0),
    ("StartsUsing", "A743", 253400.0, "ravenous-saber-1-2568", 3400.0),
  ]->Array.forEach(((kind, id, atMs, next, delay)) =>
    check("recovers on " ++ kind ++ " " ++ id ++ " with the same forecast as a full pull", () => {
      let full = pull(raid)->action(atMs, kind, "Howling Blade", id)->forecast(30000.0, 100)
      let recovered = idle(raid)->action(atMs, kind, "Howling Blade", id)->forecast(30000.0, 100)
      equal(projections(recovered), projections(full))
      equal(bySuffix(recovered, next), Some(delay))
    })
  )
  check("forecasts the post-adds cycle and corrects on Wolves' Reign", () => {
    let initial = pull(raid)->advance(281700.0)
    let delay = frame => forecast(frame, 10000.0, 30)->bySuffix("wolves-reign-circles-2831")
    let approaching = advance(initial, 486700.0)
    equal(delay(approaching), Some(2400.0))
    let nominal = advance(approaching, 487700.0)
    equal(delay(nominal), Some(1400.0))
    let repeated = nominal->ability(488000.0, "Howling Blade", "A910")
    equal(delay(repeated), Some(1400.0))
  })
}
