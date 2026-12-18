module S = TimelineSourceParity
module F = DawntrailTimelineFixture
open F

module R2N = {
  let raid = load("r2n")
  let check = (title, run) => F.check(raid.name, title, run)
  let boss = "Honey B. Lovely"
  check(
    "preserves source rows, durations and synchronization including the terminal loop alias",
    () => {
      requireSource(raid)
      compareSource(
        raid,
        row => row.visible && row.atMs < 510200.0,
        event => event.id->String.includes("/loop/") ? 297100.0 : 0.0,
      )
      let head = eventRow(raid, 299700.0)
      let terminal = eventRow(raid, 510200.0)
      equal(terminal->Option.flatMap(row => row.signal), head->Option.flatMap(row => row.signal))
      equal(terminal->Option.flatMap(row => row.jump), {"kind": "forcejump", "target": "loop"})
    },
  )
  ["Honey B. Lovely", "허니 B. 러블리"]->Array.forEach(name =>
    check("keeps hidden cast synchronization for " ++ name ++ " without placeholder rows", () => {
      let entry = registryEntry(raid.name)
      let document =
        TimelineTranslations.resolveTimelineTranslations(
          raid.authored,
          [entry.catalogs.en, entry.catalogs.ko],
        )->(compiled => TimelineDocument.read(Compiled(compiled)))
      let initial = TimelineRuntime.create(document, None, None)->combat(0.0)
      let projected = initial->cast(6100.0, name, "9164")->forecast(10000.0, 20)
      equal(bySuffix(projected, "/call-me-honey-106"), Some(5000.0))
      noPlaceholders(projected)
    })
  )
  [
    (-2501.0, 13201.0),
    (-2500.0, 10700.0),
    (0.0, 10700.0),
    (2499.0, 10700.0),
    (2500.0, 8200.0),
  ]->Array.forEach(((shift, delay)) =>
    check(
      "uses a closed lower and open upper repeat sync window at " ++ Float.toString(shift) ++ " ms",
      () => {
        let frame = ability(pull(raid), 510200.0 +. shift, boss, "9163")
        let projection = project(frame, 25000.0, 100)
        equal(frame.timelineError, None)
        equal(projection.truncated, false)
        equal(delays(projection.rows, "/honey-b-live-"), [delay])
        noDuplicates(projection.rows)
      },
    )
  )
  check(
    "projects later loops without observations and starts a fresh schedule after a wipe",
    () => {
      equal(
        pull(raid)->forecast(750000.0, 200)->delays("/honey-b-live-"),
        [70100.0, 310400.0, 520900.0, 731400.0],
      )
      let wiped = pull(raid)->wipe(400000.0)
      equal(forecast(wiped, 30000.0, 20), [])
      equal(wiped->combat(410000.0)->forecast(20000.0, 20)->firstDelay, Some(10600.0))
    },
  )
  ["9A7E", "917B", "917D", "9B8D"]->Array.forEach(id =>
    check("does not guess a position from recurring ability " ++ id, () =>
      equal((idle(raid)->ability(10000.0, boss, id)).running, false)
    )
  )
  check("recovers at Heartsore without replaying the opening or restarting an active step", () => {
    let recovered = idle(raid)->ability(10000.0, boss, "917A")
    let projected = forecast(recovered, 15000.0, 20)
    equal(bySuffix(projected, "/fracture-971"), Some(9000.0))
    equal(bySuffix(projected, "/call-me-honey-106"), None)
    equal((recovered->ability(10001.0, boss, "917A")).serial, recovered.serial)
    let active = pull(raid)->advance(200000.0)
    let repeated = active->ability(200001.0, boss, "917A")
    equal(repeated.serial, active.serial)
    equal(repeated.clocks, active.clocks)
  })
  check("uses the literal dot in boss names", () => {
    let frame = pull(raid)->cast(6100.0, "Honey BX Lovely", "9164")
    equal(frame->forecast(10000.0, 20)->bySuffix("/call-me-honey-106"), Some(4500.0))
  })
}

module R3N = {
  let raid = load("r3n")
  let check = (title, run) => F.check(raid.name, title, run)
  let boss = "Brute Bomber"
  let spin = "/infernal-spin-cast-2622"
  check(
    "preserves source events, duration bars and exact synchronization without activating commented signals",
    () => {
      requireSource(raid)
      compareSource(
        raid,
        row => row.visible && row.atMs < 434800.0,
        event => event.id->String.includes("/loop/") ? 252600.0 : 0.0,
      )
      equal(
        eventRow(raid, 434800.0)->Option.flatMap(row => row.signal),
        eventRow(raid, 255200.0)->Option.flatMap(row => row.signal),
      )
    },
  )
  [boss, "브루트 봄버"]->Array.forEach(name =>
    check("corrects the hidden opening sync for " ++ name, () => {
      let frame = TimelineRuntime.create(sessionDocument(raid.name), None, None)
      let projected = frame->combat(0.0)->cast(13500.0, name, "93D6")->forecast(15000.0, 20)
      equal(bySuffix(projected, "/brutal-impact-x4-177"), Some(4700.0))
      noPlaceholders(projected)
    })
  )
  [
    (-2501.0, 9501.0),
    (-2500.0, 7000.0),
    (0.0, 7000.0),
    (2499.0, 7000.0),
    (2500.0, 4500.0),
  ]->Array.forEach(((shift, delay)) =>
    check(
      "keeps the loop head's closed lower/open upper window at " ++ Float.toString(shift) ++ " ms",
      () => {
        let frame = pull(raid)->ability(434800.0 +. shift, boss, "93AB")
        let projected = forecast(frame, 20000.0, 100)
        equal(frame.timelineError, None)
        equal(bySuffix(projected, spin), Some(delay))
        noDuplicates(projected)
      },
    )
  )
  check("projects repeated Infernal Spin and clears the schedule on a wipe", () => {
    let projection = pull(raid)->project(650000.0, 200)
    equal(projection.truncated, false)
    equal(
      projection.rows
      ->Array.filter(row => row.eventId->String.endsWith(spin))
      ->Array.map(row => row.remainingMs),
      [262200.0, 441800.0, 621400.0],
    )
    let wiped = pull(raid)->wipe(300000.0)
    equal(forecast(wiped, 20000.0, 20), [])
    equal(wiped->combat(301000.0)->forecast(20000.0, 20)->firstDelay, Some(17700.0))
  })
  check("recovers at Doping without replaying earlier cues or restarting active execution", () => {
    let recovered = idle(raid)->ability(10000.0, boss, "93BE")
    let projected = forecast(recovered, 45000.0, 100)
    equal(bySuffix(projected, "/lariat-combo-cast-2037"), Some(38000.0))
    equal(bySuffix(projected, "/brutal-impact-x4-177"), None)
    equal((recovered->ability(10001.0, boss, "93BE")).serial, recovered.serial)
    let active = pull(raid)->advance(300000.0)
    let repeated = active->ability(300001.0, boss, "93BE")
    equal(repeated.serial, active.serial)
    equal(repeated.clocks, active.clocks)
  })
  ["93D6", "93B2", "93B6", "9B42", "9ADC"]->Array.forEach(id =>
    check("does not infer a position from recurring ability " ++ id, () =>
      equal((idle(raid)->ability(10000.0, boss, id)).running, false)
    )
  )
}

module R4N = {
  let raid = load("r4n")
  let check = (title, run) => F.check(raid.name, title, run)
  let boss = "Wicked Thunder"
  let cannon = "/wicked-hypercannon-"
  check(
    "preserves source event times, duration bars and syncs after rotating the final loop",
    () => {
      requireSource(raid)
      let ending = [1005000.0, 1026300.0, 1029300.0, 1030300.0]
      compareSource(
        raid,
        row => row.visible && (row.atMs < 431700.0 || ending->Array.includes(row.atMs)),
        event => {
          let loop = event.id->String.includes("/loop/")
          if event.id->String.startsWith("ending/") {
            loop ? 1016000.0 : 1000000.0
          } else if loop {
            215600.0
          } else {
            0.0
          }
        },
      )
      equal(
        first(raid).syncs->Array.map(sync => authoredSync(sync.signal, 0.0)),
        rows(raid)
        ->Array.filter(row => !row.visible && row.jump->Option.isNone && row.atMs < 218200.0)
        ->Array.flatMap(sourceSync),
      )
    },
  )
  ["92AD", "92B0"]->Array.forEach(id =>
    check("recovers at the unique Threefold Blast " ++ id, () => {
      let frame = idle(raid)->ability(10000.0, boss, id)
      equal(frame.phaseId, Some("fight/main"))
      equal(frame->forecast(30000.0, 100)->bySuffix("/fourfold-blast-1218"), Some(20400.0))
    })
  )
  [100000.0, 400000.0, 700000.0]->Array.forEach(atMs =>
    check(
      "switches to soft enrage at observed HP push " ++
      Float.toString(atMs) ++ " and removes normal-loop predictions",
      () => {
        let frame = pull(raid)->cast(atMs, boss, "92B1")
        equal(frame.phaseId, Some("ending/main"))
        let rows = frame->forecast(90000.0, 100)
        equal(rows->Array.every(row => row.eventId->String.startsWith("ending/")), true)
        equal(delays(rows, cannon), [5000.0, 30300.0, 55600.0, 80900.0])
        equal(delays(rows, "/thunderslam-"), [26300.0, 29300.0, 51600.0, 54600.0, 76900.0, 79900.0])
        equal((frame->cast(atMs +. 1.0, boss, "92B1")).serial, frame.serial)
      },
    )
  )
  check("cold-recovers directly at the first Hypercannon and clears it on wipe", () => {
    let frame = idle(raid)->cast(10000.0, boss, "92B1")
    equal(frame.phaseId, Some("ending/main"))
    equal(frame->forecast(10000.0, 20)->firstDelay, Some(5000.0))
    equal(frame->wipe(11000.0)->forecast(10000.0, 20), [])
  })
  ["9BBF", "92C7", "92C6", "92B2", "9B56"]->Array.forEach(id =>
    check("does not infer progress from recurring " ++ id, () =>
      equal((idle(raid)->ability(10000.0, boss, id)).running, false)
    )
  )
  [
    (-2501.0, 11701.0),
    (-2500.0, 9200.0),
    (0.0, 9200.0),
    (2499.0, 9200.0),
    (2500.0, 6700.0),
  ]->Array.forEach(((shift, delay)) =>
    check(
      "keeps the normal-loop head sync across the boundary at " ++ Float.toString(shift) ++ " ms",
      () => {
        let frame = pull(raid)->ability(431700.0 +. shift, boss, "9BBF")
        equal(frame->forecast(15000.0, 30)->bySuffix("/sidewise-spark-clone-2274"), Some(delay))
      },
    )
  )
  check("accepts a late final-loop hit while forecasting the next cannon", () => {
    let frame = idle(raid)->cast(0.0, boss, "92B1")->ability(56000.0, boss, "92B2")
    equal(frame->forecast(30000.0, 30)->delays(cannon), [9700.0, 25300.0])
  })
}

module R4S = {
  let raid = load("r4s")
  let check = (title, run) => F.check(raid.name, title, run)
  let boss = "Wicked Thunder"
  check("preserves every visible source row, duration and synchronization window", () => {
    requireSource(raid)
    compareSource(raid, row => row.visible, _ => 0.0)
    equal(
      first(raid).syncs->Array.map(sync => authoredSync(sync.signal, 0.0)),
      rows(raid)->Array.filter(normalSync)->Array.flatMap(sourceSync),
    )
  })
  [
    ("Ability", "98D3", 313700.0, "fulminous-field-1-3239", 10200.0),
    ("StartsUsing", "95F2", 403100.0, "cross-tail-switch-x10-4081", 5000.0),
  ]->Array.forEach(((kind, id, atMs, nextId, delay)) =>
    check(
      "recovers from " ++ kind ++ " " ++ id ++ " and projects the same future as full-start",
      () => {
        let recovered = idle(raid)->action(atMs, kind, boss, id)
        let full = pull(raid)->action(atMs, kind, boss, id)
        let projected = forecast(recovered, 500000.0, 200)
        equal(bySuffix(projected, "/" ++ nextId), Some(delay))
        equal(positive(projected), forecast(full, 500000.0, 200)->positive)
        equal((recovered->action(atMs +. 1.0, kind, boss, id)).serial, recovered.serial)
      },
    )
  )
  ["95EF", "95C5", "95D6", "962F", "9614"]->Array.forEach(id =>
    check("does not guess a cold-start origin from " ++ id, () =>
      equal((idle(raid)->ability(1000.0, boss, id)).running, false)
    )
  )
  [boss, "위키드 선더"]->Array.forEach(name =>
    check("recovers with literal localized boss name " ++ name, () => {
      let frame = TimelineRuntime.create(sessionDocument(raid.name), None, None)
      equal(frame->cast(1000.0, name, "95F2")->forecast(6000.0, 20)->lastDelay, Some(5000.0))
    })
  )
  check("projects through enrage and clears forecasts on wipe", () => {
    let frame = pull(raid)
    let projection = frame->project(810000.0, 200)
    equal(projection.truncated, false)
    equal(lastDelay(projection.rows), Some(804500.0))
    let wiped = frame->wipe(1000.0)
    equal(forecast(wiped, 810000.0, 200), [])
    equal(wiped->combat(2000.0)->forecast(20000.0, 20)->firstDelay, Some(15600.0))
  })
}
