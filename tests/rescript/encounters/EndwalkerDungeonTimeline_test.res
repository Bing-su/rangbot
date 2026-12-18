open TimelineFixture

@module("#src/content/encounters/06-ew/dungeons/the-lunar-subterrane/timeline.kdl?raw")
external lunarTimeline: string = "default"
@module("$project/tests/fixtures/cactbot/the_lunar_subterrane.txt?raw")
external lunarSource: string = "default"
@module("#src/content/encounters/06-ew/dungeons/the-stigma-dreamscape/timeline.kdl?raw")
external stigmaTimeline: string = "default"
@module("$project/tests/fixtures/cactbot/stigma_dreamscape.txt?raw")
external stigmaSource: string = "default"
@module("#src/content/encounters/06-ew/dungeons/the-tower-of-zot/timeline.kdl?raw")
external zotTimeline: string = "default"
@module("$project/tests/fixtures/cactbot/the_tower_of_zot.txt?raw")
external zotSource: string = "default"

type prediction = {id: string, delay: float}
type arenaRestart = {arena: string, atMs: float, next: prediction}
let prediction = (id, delay) => {id, delay}
let restart = (arena, atMs, id, delay) => {arena, atMs, next: prediction(id, delay)}

let remapIds = (event: Source.sourceRow, rules) =>
  switch event.signal {
  | Some(signal) =>
    let first = signal.fields->Dict.get("id")->Option.flatMap(ids => ids->Array.get(0))
    switch first->Option.flatMap(id => rules->Map.get(id)) {
    | Some(ids) =>
      let fields = signal.fields->Dict.copy
      fields->Dict.set("id", ids)
      {...event, signal: Some({...signal, fields})}
    | None => event
    }
  | None => event
  }
let scopes = (frame: TimelineState.frame) => frame.scopes->Array.map(scope => scope.id)
let verifyRestart = (dungeon, fresh, upcoming, {arena, atMs, next}) =>
  Vitest.verify(dungeon ++ " restarts arena " ++ arena ++ " on a new seal", () => {
    let first = seal(fresh, 0.0, arena)
    let retry = seal(first, atMs, arena)
    equal(scopes(retry) != scopes(first), true)
    upcoming(retry, next.id, next.delay)
  })

module Lunar = {
  type rotation = {
    boss: string,
    arena: string,
    origin: float,
    start: float,
    repeat: float,
    id: string,
    source: string,
    beforeMs: float,
    afterMs: float,
    next: prediction,
    late: prediction,
  }
  let fixture = load("the_lunar_subterrane", lunarTimeline, lunarSource)
  let fresh = idle(fixture)
  let nextRow = (frame, id, delay) => forecastRows(frame, 90000.0, 70.0)->predicted(id, delay)
  let rotations: array<rotation> = [
    {
      boss: "dark-elf",
      arena: "1153",
      origin: 1000000.0,
      start: 1067200.0,
      repeat: 1140400.0,
      id: "87D9",
      source: "Dark Elf",
      beforeMs: 36500.0,
      afterMs: 36500.0,
      next: prediction("sorcerous-shroud-10773", 10100.0),
      late: prediction("staff-smite-11096", 42400.0),
    },
    {
      boss: "antlion",
      arena: "1154",
      origin: 2000000.0,
      start: 2270000.0,
      repeat: 2330300.0,
      id: "8808",
      source: "Damcyan Antlion",
      beforeMs: 16200.0,
      afterMs: 13900.0,
      next: prediction("antlion-march-22782", 8200.0),
      late: prediction("landslip-22908", 20800.0),
    },
    {
      boss: "durante",
      arena: "1155",
      origin: 3000000.0,
      start: 3180600.0,
      repeat: 3303700.0,
      id: "88B3",
      source: "Durante",
      beforeMs: 61500.0,
      afterMs: 61500.0,
      next: prediction("north-31857", 5100.0),
      late: prediction("antipodal-assault-32484", 67800.0),
    },
  ]
  let sigil = Map.fromArray([("87D[BC]", ["87DB", "87DC"])])
  let verifySchedule = spec =>
    Vitest.verify(
      "The Lunar Subterrane preserves " ++ spec.boss ++ " source rows and forced jump",
      () => {
        requireSource(fixture)
        let {boss, origin, start, repeat, id, source, beforeMs, afterMs} = spec
        let openingId = boss ++ "/opening"
        let rotationId = boss ++ "/rotation"
        let rows = fixture.rows->Array.map(row => remapIds(row, sigil))
        let terminal = rows->Array.find(row => row.atMs == repeat)
        let jump: Source.jump = {kind: "forcejump", target: jumpTarget(start)}
        let fields = Dict.fromArray([("id", [id]), ("source", [source])])
        let signal: Source.sourceSignal = {kind: "Ability", fields}
        equal(terminal->Option.flatMap(row => row.jump), Some(jump))
        equal(terminal->Option.flatMap(row => row.signal), Some(signal))
        let opening = rows->Array.filter(row => row.atMs > origin && row.atMs < start)
        schedule(fixture, openingId, origin, opening)
        let repeating = rowsIn(rows, start, repeat)->withoutEntry(start)
        schedule(fixture, rotationId, start, repeating)
        let rotation = phase(fixture, rotationId)
        let anchors: array<Source.comparedSignal> = [
          {
            kind: "Ability",
            fields,
            atMs: Some(start -. origin),
            beforeMs: 2500.0,
            afterMs: Some(2500.0),
          },
          {kind: "Ability", fields, atMs: Some(repeat -. start), beforeMs, afterMs: Some(afterMs)},
        ]
        equal(rotation.enter->Array.map(Source.authoredSignal), anchors)
        equal(
          rotation.after,
          [
            {"from": openingId, "atMs": start -. origin},
            {"from": rotationId, "atMs": repeat -. start},
          ],
        )
      },
    )

  let verifyEntry = spec =>
    Vitest.verify(
      "The Lunar Subterrane enters " ++ spec.boss ++ " rotation on the observation or deadline",
      () => {
        let {boss, arena, origin, start, id, source, next} = spec
        let at = start -. origin
        let opening = seal(fresh, 0.0, arena)
        let openingId = Some(boss ++ "/opening")
        equal(ability(fresh, at, source, id).running, false)
        equal(ability(opening, at -. 2501.0, source, id).phaseId, openingId)
        equal(cast(opening, at -. 1.0, source, id).phaseId, openingId)
        equal(ability(opening, at -. 1.0, "Other", id).phaseId, openingId)
        [
          ability(opening, at -. 2500.0, source, id),
          advance(opening, at),
        ]->Array.forEach(rotated => {
          equal(rotated.phaseId, Some(boss ++ "/rotation"))
          nextRow(rotated, boss ++ "/rotation/" ++ next.id, next.delay)
        })
      },
    )

  let verifyRepeat = spec =>
    Vitest.verify(
      "The Lunar Subterrane replays early, omitted and late repeats for " ++ spec.boss,
      () => {
        let {boss, arena, origin, start, repeat, id, source, beforeMs, afterMs, next, late} = spec
        let active = advance(seal(fresh, 0.0, arena), start -. origin)
        let turn = repeat -. origin
        let see = (frame, at) => ability(frame, at, source, id)
        equal(scopes(see(active, turn -. beforeMs -. 1.0)), scopes(active))
        equal(scopes(cast(active, turn -. 1.0, source, id)), scopes(active))
        [see(active, turn -. beforeMs), advance(active, turn)]->Array.forEach(rotated => {
          equal(scopes(rotated) != scopes(active), true)
          nextRow(rotated, boss ++ "/rotation/" ++ next.id, next.delay)
        })
        let forced = advance(active, turn)
        let onEdge = see(forced, turn +. afterMs -. 1.0)
        equal(scopes(onEdge), scopes(forced))
        nextRow(onEdge, boss ++ "/rotation/" ++ late.id, late.delay)
        let outside = see(forced, turn +. afterMs)
        equal(scopes(outside), scopes(forced))
        nextRow(outside, boss ++ "/rotation/" ++ late.id, late.delay -. afterMs)
      },
    )

  rotations->Array.forEach(verifySchedule)
  rotations->Array.forEach(verifyEntry)
  rotations->Array.forEach(verifyRepeat)
  Vitest.verify(
    "The Lunar Subterrane retains Antlion's final middle reposition within the rotation",
    () => {
      let current = advance(seal(fresh, 0.0, "1154"), 270000.0)
      let see = at => ability(current, at, "Damcyan Antlion", "8808")
      let observed = see(297900.0)
      equal(scopes(observed), scopes(current))
      nextRow(observed, "antlion/rotation/earthen-geyser-23040", 6100.0)
      let delayed = see(303000.0)
      equal(scopes(delayed), scopes(current))
      nextRow(delayed, "antlion/rotation/earthen-geyser-23040", 1000.0)
    },
  )
  ["87DB", "87DC"]->Array.forEach(id =>
    Vitest.verify("The Lunar Subterrane synchronizes Shadowy Sigil on " ++ id, () => {
      let sync = ability(seal(fresh, 0.0, "1153"), 28000.0, "Dark Elf", id)
      equal(sync.phaseId, Some("dark-elf/opening"))
      nextRow(sync, "dark-elf/opening/explosion-10275", 400.0)
    })
  )
  [
    restart("1153", 45000.0, "dark-elf/opening/hexing-staves-10090", 9000.0),
    restart("1154", 100000.0, "antlion/opening/sandblast-20145", 14500.0),
    restart("1155", 350000.0, "durante/opening/old-magic-30123", 12300.0),
  ]->Array.forEach(verifyRestart("The Lunar Subterrane", fresh, nextRow, _))
}

module Stigma = {
  type rotation = {
    boss: string,
    arena: string,
    origin: float,
    start: float,
    repeat: float,
    end: float,
    windowMs: float,
    id: string,
    source: string,
    next: string,
    tail: string,
    delay: float,
  }
  let fixture = load("stigma_dreamscape", stigmaTimeline, stigmaSource)
  let fresh = idle(fixture)
  let nextRow = (frame, id, delay) => forecastRows(frame, 20000.0, 30.0)->predicted(id, delay)
  let rotations: array<rotation> = [
    {
      boss: "proto-omega",
      arena: "ECF",
      origin: 0.0,
      start: 65600.0,
      repeat: 120400.0,
      end: 1000000.0,
      windowMs: 2500.0,
      id: "6327",
      source: "Mark II Guided Missile",
      next: "electric-slide-730",
      tail: "electric-slide-1278",
      delay: 7400.0,
    },
    {
      boss: "arch-lambda",
      arena: "ED0",
      origin: 1000000.0,
      start: 1080900.0,
      repeat: 1151000.0,
      end: 2000000.0,
      windowMs: 30000.0,
      id: "63B5",
      source: "Arch-Lambda",
      next: "auto-mobile-assault-cannon-10986",
      tail: "auto-mobile-assault-cannon-11687",
      delay: 17700.0,
    },
  ]
  let verifySchedule = spec =>
    Vitest.verify(
      "The Stigma Dreamscape preserves " ++ spec.boss ++ " rows, jump and clock syncs",
      () => {
        requireSource(fixture)
        let {boss, origin, start, repeat, end} = spec
        let openingId = boss ++ "/opening"
        let rotationId = boss ++ "/rotation"
        let opening = fixture.rows->Array.filter(row => row.atMs > origin && row.atMs < start)
        schedule(fixture, openingId, origin, opening)
        let rotation = phase(fixture, rotationId)
        let rows = rowsIn(fixture.rows, start, end)
        let isAnchor = (row: Source.sourceRow) => row.atMs == start || row.atMs == repeat
        let anchors =
          rows
          ->Array.filter(isAnchor)
          ->Array.flatMap(row => {
            if row.signal->Option.isNone {
              JsError.throwWithMessage("Missing source anchor for " ++ boss)
            }
            Source.sourceSignals(row, row.atMs == start ? origin : start)
          })
        equal(rotation.enter->Array.map(Source.authoredSignal), anchors)
        equal(rotation.enter->Array.map(signal => signal.from), [Some(openingId), Some(rotationId)])
        equal(rotation.after, [{"from": openingId, "atMs": start -. origin}])
        schedule(
          fixture,
          rotationId,
          start,
          rows->Array.map(row => isAnchor(row) ? {...row, signal: None} : row),
        )
      },
    )

  let verifyEntry = spec =>
    Vitest.verify(
      "The Stigma Dreamscape checks " ++ spec.boss ++ " opening, entry and late clock correction",
      () => {
        let {boss, arena, origin, start, windowMs, id, source, next, delay} = spec
        let at = start -. origin
        let rotationId = boss ++ "/rotation"
        let nextId = rotationId ++ "/" ++ next
        equal(ability(fresh, at, source, id).running, false)
        let opening = seal(fresh, 0.0, arena)
        let openingId = Some(boss ++ "/opening")
        equal(cast(opening, at -. 1.0, source, id).phaseId, openingId)
        equal(ability(opening, at -. 1.0, "Other Actor", id).phaseId, openingId)
        equal(ability(opening, at -. windowMs -. 1.0, source, id).phaseId, openingId)
        let early = ability(opening, at -. windowMs, source, id)
        equal(early.phaseId, Some(rotationId))
        nextRow(early, nextId, delay)
        let fallback = advance(opening, at)
        equal(fallback.phaseId, Some(rotationId))
        nextRow(fallback, nextId, delay)
        let late = ability(fallback, at +. 100.0, source, id)
        equal(scopes(late), scopes(fallback))
        nextRow(late, nextId, delay)
      },
    )

  let verifyRepeat = spec =>
    Vitest.verify(
      "The Stigma Dreamscape checks " ++ spec.boss ++ " repeat bounds and missed effect",
      () => {
        let {boss, arena, origin, start, repeat, windowMs, id, source, next, tail, delay} = spec
        let active = advance(seal(fresh, 0.0, arena), start -. origin)
        let at = repeat -. origin
        [at -. windowMs, at +. 100.0, at +. windowMs -. 1.0]->Array.forEach(atMs => {
          let restarted = ability(active, atMs, source, id)
          equal(scopes(restarted) != scopes(active), true)
          nextRow(restarted, boss ++ "/rotation/" ++ next, delay)
        })
        [at -. windowMs -. 1.0, at +. windowMs]->Array.forEach(atMs =>
          equal(scopes(ability(active, atMs, source, id)), scopes(active))
        )
        let missed = advance(active, at +. 100.0)
        equal(scopes(missed), scopes(active))
        nextRow(missed, boss ++ "/rotation/" ++ tail, delay -. 100.0)
      },
    )

  rotations->Array.forEach(verifySchedule)
  Vitest.verify(
    "The Stigma Dreamscape retains Stigma-4's tentative rows and hidden anchors",
    () => {
      requireSource(fixture)
      let rows = fixture.rows->Array.filter(row => row.atMs > 2000000.0)
      schedule(fixture, "stigma-4/opening", 2000000.0, rows)
      equal(phase(fixture, "stigma-4/opening").after, [])
    },
  )
  rotations->Array.forEach(verifyEntry)
  rotations->Array.forEach(verifyRepeat)
  Vitest.verify(
    "The Stigma Dreamscape distinguishes Arch-Lambda's opening Wheel from later anchors",
    () => {
      let wheel = ability(seal(fresh, 0.0, "ED0"), 12000.0, "Arch-Lambda", "63B5")
      equal(wheel.phaseId, Some("arch-lambda/opening"))
      nextRow(wheel, "arch-lambda/opening/auto-mobile-assault-cannon-10284", 17700.0)
    },
  )
  [
    restart("ECF", 50000.0, "proto-omega/opening/side-cannons-126", 12600.0),
    restart("ED0", 175000.0, "arch-lambda/opening/wheel-10107", 10700.0),
    restart("ED2", 300000.0, "stigma-4/opening/ai-takeover-20100", 10000.0),
  ]->Array.forEach(verifyRestart("The Stigma Dreamscape", fresh, nextRow, _))
}

module Zot = {
  let fixture = load("the_tower_of_zot", zotTimeline, zotSource)
  let substitutions = Map.fromArray([
    ("6(29A|31[BCD])", ["629A", "631B", "631C", "631D"]),
    ("62A[CDE]", ["62AC", "62AD", "62AE"]),
  ])
  let retain = (origin, row: Source.sourceRow) =>
    // Arena starts and rotation bounds are step entries.
    if row.atMs == origin || row.jump->Option.isSome {
      row.visible ? Some({...row, signal: None}) : None
    } else {
      Some(remapIds(row, substitutions))
    }
  [
    section("minduruva/opening", 0.0, 160100.0),
    section("minduruva/rotation", 160100.0, 1000000.0),
    section("sanduruva/opening", 1000000.0, 1055800.0),
    section("sanduruva/rotation", 1055800.0, 2000000.0),
    section("magus-sisters/opening", 2000000.0, 2075100.0),
    section("magus-sisters/rotation", 2075100.0, Float.Constants.positiveInfinity),
  ]->Array.forEach(({id, origin, end}) =>
    Vitest.verify("The Tower of Zot preserves the local source schedule for " ++ id, () => {
      requireSource(fixture)
      schedule(
        fixture,
        id,
        origin,
        rowsIn(fixture.rows, origin, end)->Array.filterMap(retain(origin, _)),
      )
    })
  )
  Vitest.verify(
    "The Tower of Zot clears an early kill and starts the next arena on its own seal",
    () => {
      let first = seal(idle(fixture), 1000.0, "E95")
      forecastRows(first, 10000.0, 5.0)->predicted("minduruva/opening/manusya-bio-89", 8900.0)
      let unsealed = wipeArena(first, 30000.0)
      equal(unsealed.running, false)
      equal(forecastRows(unsealed, 40000.0, 15.0), [])
      let second = seal(unsealed, 90000.0, "E96")
      let wiped = wipeArena(second, 96000.0)
      [second, seal(wiped, 101000.0, "E96")]->Array.forEach(frame =>
        forecastRows(frame, 10000.0, 5.0)->predicted(
          "sanduruva/opening/isitva-siddhi-10093",
          9300.0,
        )
      )
    },
  )
  [
    ("62AA", "Sanduruva", 134700.0, 9100.0),
    ("62AB", "Cinduruva", 134800.0, 9000.0),
    ("62AE", "Minduruva", 135600.0, 8200.0),
  ]->Array.forEach(((id, source, at, remainingMs)) =>
    Vitest.verify("The Tower of Zot repeats on " ++ id ++ " from the sole surviving sister", () => {
      let opening = seal(idle(fixture), 0.0, "E97")
      let rotation = advance(opening, 75100.0)
      let repeated = ability(rotation, at, source, id)
      equal(repeated.serial > rotation.serial, true)
      let delta =
        forecastRows(repeated, 15000.0, 10.0)->Array.some(
          row =>
            row.eventId == "magus-sisters/rotation/delta-blizzard-fire-thunder-iii-20894" &&
            row.remainingMs == remainingMs &&
            row.durationMs == 10000.0,
        )
      equal(delta, true)
    })
  )
}
