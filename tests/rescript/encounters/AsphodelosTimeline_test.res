open TimelineFixture

@module("#src/content/encounters/06-ew/raids/p1n/timeline.kdl?raw")
external p1nKdl: string = "default"
@module("#src/content/encounters/06-ew/raids/p1s/timeline.kdl?raw")
external p1sKdl: string = "default"
@module("#src/content/encounters/06-ew/raids/p2n/timeline.kdl?raw")
external p2nKdl: string = "default"
@module("#src/content/encounters/06-ew/raids/p2s/timeline.kdl?raw")
external p2sKdl: string = "default"
@module("#src/content/encounters/06-ew/raids/p3n/timeline.kdl?raw")
external p3nKdl: string = "default"
@module("#src/content/encounters/06-ew/raids/p3s/timeline.kdl?raw")
external p3sKdl: string = "default"
@module("#src/content/encounters/06-ew/raids/p4n/timeline.kdl?raw")
external p4nKdl: string = "default"
@module("#src/content/encounters/06-ew/raids/p4s/timeline.kdl?raw")
external p4sKdl: string = "default"
@module("$project/tests/fixtures/cactbot/p1n.txt?raw") external p1nSource: string = "default"
@module("$project/tests/fixtures/cactbot/p1s.txt?raw") external p1sSource: string = "default"
@module("$project/tests/fixtures/cactbot/p2n.txt?raw") external p2nSource: string = "default"
@module("$project/tests/fixtures/cactbot/p2s.txt?raw") external p2sSource: string = "default"
@module("$project/tests/fixtures/cactbot/p3n.txt?raw") external p3nSource: string = "default"
@module("$project/tests/fixtures/cactbot/p3s.txt?raw") external p3sSource: string = "default"
@module("$project/tests/fixtures/cactbot/p4n.txt?raw") external p4nSource: string = "default"
@module("$project/tests/fixtures/cactbot/p4s.txt?raw") external p4sSource: string = "default"

type prediction = {id: string, remainingMs: float}
type repeat = {
  raid: string,
  fixture: fixture,
  boss: string,
  actionId: string,
  first: float,
  sourceJump: float,
  repeatOffset: float,
  ignored: float,
  restartAt: float,
  wipeAt: float,
  retryAt: float,
  rotation: prediction,
  retry: prediction,
  tail: array<float>,
}

let repeatSignals = (boss, actionId, first, repeatOffset): array<Source.comparedSignal> => {
  let fields = Dict.fromArray([("id", [actionId]), ("source", [boss])])
  [
    {kind: "Ability", fields, atMs: Some(first), beforeMs: 2500.0, afterMs: Some(2500.0)},
    {kind: "Ability", fields, atMs: Some(repeatOffset), beforeMs: 50000.0, afterMs: Some(50000.0)},
  ]
}
let repeatSchedule = (
  fixture,
  rows: array<Source.sourceRow>,
  boss,
  actionId,
  first,
  last,
  offset,
) => {
  requireSource(fixture)
  schedule(fixture, "fight/opening", 0.0, rowsIn(rows, Float.Constants.negativeInfinity, first))
  schedule(
    fixture,
    "fight/rotation",
    first,
    rowsIn(rows, first, Float.Constants.positiveInfinity)->withoutTransition(first),
  )
  let sourceJump = rows->Array.find(row => row.atMs == last)->Option.flatMap(row => row.jump)
  let expected: Source.jump = {kind: "jump", target: jumpTarget(first)}
  equal(sourceJump, Some(expected))
  equal(
    phase(fixture, "fight/rotation").enter->Array.map(Source.authoredSignal),
    repeatSignals(boss, actionId, first, offset),
  )
}
let verifyRepeat = spec => {
  let {fixture, boss, actionId} = spec
  let see = (frame, atMs) => ability(frame, atMs, boss, actionId)
  Vitest.verify(spec.raid ++ " preserves the source rows and the repeat window", () =>
    repeatSchedule(
      fixture,
      fixture.rows->withoutWipe,
      boss,
      actionId,
      spec.first,
      spec.sourceJump,
      spec.repeatOffset,
    )
  )
  Vitest.verify(
    spec.raid ++ " follows the late center action and resets the current rotation once",
    () => {
      let first = see(pull(fixture), spec.first)
      let intermediate = see(first, spec.ignored)
      equal(intermediate.serial, first.serial)
      let next = see(intermediate, spec.restartAt)
      let duplicate = see(next, spec.restartAt +. 100.0)
      equal(duplicate.serial, next.serial)
      forecastRows(duplicate, 12000.0, 20.0)->predicted(spec.rotation.id, spec.rotation.remainingMs)
      let wiped = wipe(duplicate, spec.wipeAt)
      equal(wiped.running, false)
      forecastRows(combat(wiped, spec.retryAt), 18000.0, 20.0)->predicted(
        spec.retry.id,
        spec.retry.remainingMs,
      )
    },
  )
  Vitest.verify(spec.raid ++ " forecasts the tail when the repeat action is absent", () => {
    let tail = advance(pull(fixture), spec.sourceJump +. 100.0)
    equal(forecastRows(tail, 100000.0, 20.0)->Array.map(row => row.remainingMs), spec.tail)
    equal(see(idle(fixture), spec.sourceJump).running, false)
  })
}

verifyRepeat({
  raid: "P1N",
  fixture: load("p1n", p1nKdl, p1nSource),
  boss: "Erichthonios",
  actionId: "65F5",
  first: 188300.0,
  sourceJump: 360000.0,
  repeatOffset: 171700.0,
  ignored: 232900.0,
  restartAt: 365000.0,
  wipeAt: 366000.0,
  retryAt: 370000.0,
  rotation: {id: "fight/rotation/aetherflail-left-aetherflail-right-1987", remainingMs: 10300.0},
  retry: {id: "fight/opening/gaoler-s-flail-left-gaoler-s-flail-right-174", remainingMs: 17400.0},
  tail: [10200.0, 10300.0, 21300.0, 21400.0, 25800.0, 31100.0, 38200.0, 44400.0],
})
verifyRepeat({
  raid: "P2N",
  fixture: load("p2n", p2nKdl, p2nSource),
  boss: "Hippokampos",
  actionId: "6835",
  first: 201000.0,
  sourceJump: 392300.0,
  repeatOffset: 191300.0,
  ignored: 318900.0,
  restartAt: 396000.0,
  wipeAt: 397000.0,
  retryAt: 400000.0,
  rotation: {id: "fight/rotation/sewage-deluge-2086", remainingMs: 7500.0},
  retry: {id: "fight/opening/murky-depths-143", remainingMs: 14300.0},
  tail: [7300.0, 25800.0, 33700.0, 49400.0],
})

module Shackles = {
  type route = {name: string, id: string, first: string, delay: float, join: float}
  let fixture = load("p1s", p1sKdl, p1sSource)
  let see = (frame, atMs, id) => ability(frame, atMs, "Erichthonios", id)
  let routes: array<route> = [
    {
      name: "time-first",
      id: "661C",
      first: "pitiless-flail-of-grace-pitiless-flail-of-purgation-6251",
      delay: 7300.0,
      join: 485500.0,
    },
    {
      name: "aetherial-first",
      id: "6625",
      first: "aetherchain-10219",
      delay: 11100.0,
      join: 484300.0,
    },
  ]
  let visible = (frame, id, duration) =>
    forecastRows(frame, 120000.0, 100.0)->predicted(id, duration)
  let path = "fight/opening/shackles/"
  let finalAttack = "fight/final/powerful-fire-powerful-light-10986"
  routes->Array.forEach(route =>
    Vitest.verify("P1S keeps " ++ route.name ++ " offsets and rejoins on Warder's Wrath", () => {
      let branch = see(pull(fixture), 417800.0, route.id)
      visible(branch, path ++ route.name ++ "/" ++ route.first, route.delay)
      let final = see(branch, route.join, "662A")
      equal(final.phaseId, Some("fight/final"))
      visible(final, finalAttack, 21300.0)
    })
  )
  Vitest.verify("P1S keeps both paths conditional when the ordering effect is too early", () => {
    let unmatched = see(pull(fixture), 397799.0, "661C")
    let forecast = project(unmatched, 120000.0, 100.0)
    equal(
      forecast.alternatives->Array.map(option => option.optionId),
      [path ++ "time-first", path ++ "aetherial-first"],
    )
  })
  [false, true]->Array.forEach(omitted =>
    Vitest.verify(
      "P1S rejoins after the final Warder's Wrath, omitted=" ++ Bool.toString(omitted),
      () => {
        let before =
          pull(fixture)->see(417800.0, "661C")->see(441900.0, "662A")->see(449100.0, "65F5")
        equal(before.phaseId, Some(path ++ "time-first"))
        let frame = before->see(453900.0, "6625")->see(474200.0, "661B")
        let frame = omitted ? frame : see(frame, 485500.0, "662A")
        equal(frame.phaseId, Some(omitted ? path ++ "time-first" : "fight/final"))
        let final = see(frame, 492700.0, "65F5")
        equal(final.phaseId, Some("fight/final"))
        visible(final, finalAttack, 14100.0)
        equal(forecastRows(final, 120000.0, 100.0)->event("fight/final/warder-s-wrath-10773"), None)
      },
    )
  )
  Vitest.verify("P1S retains the pinned source schedules between observed transitions", () => {
    requireSource(fixture)
    let events = fixture.rows->withoutWipe
    [
      section("fight/opening", 0.0, 417800.0),
      section(path ++ "time-first", 617800.0, 685500.0),
      section(path ++ "aetherial-first", 1010800.0, 1077300.0),
      section("fight/final", 1077300.0, Float.Constants.positiveInfinity),
    ]->Array.forEach(({id, origin, end}) =>
      schedule(fixture, id, origin, rowsIn(events, origin, end)->withoutEntry(origin))
    )
  })
}

module Hippokampos = {
  let fixture = load("p2s", p2sKdl, p2sSource)
  let nextEvent = frame => forecastRows(frame, 10000.0, 20.0)->Array.get(0)
  let expected = (eventId, remainingMs) => {"eventId": eventId, "remainingMs": remainingMs}
  let initialCast = (frame, atMs) => cast(frame, atMs, "Hippokampos", "6833")

  Vitest.verify("P2S retains the source schedule including hidden correction windows", () => {
    requireSource(fixture)
    schedule(fixture, "fight/main", 0.0, fixture.rows->withoutWipe)
  })
  Vitest.verify("P2S corrects the clock until the opening cast window closes", () => {
    let start = pull(fixture)
    equal(start.running, true)
    nextEvent(initialCast(start, 25999.0))
    ->Vitest.expect
    ->Vitest.matches(expected("fight/main/murky-depths-160", 5000.0))
    nextEvent(initialCast(start, 26000.0))
    ->Vitest.expect
    ->Vitest.matches(expected("fight/main/doubled-impact-263", 300.0))
  })
  Vitest.verify("P2S stops on a wipe and restarts the opening on the next pull", () => {
    let stopped = wipe(pull(fixture), 8000.0)
    equal(stopped.running, false)
    equal(nextEvent(stopped), None)
    let retry = combat(stopped, 9000.0)
    equal(retry.running, true)
    forecastRows(retry, 17000.0, 20.0)
    ->Array.get(0)
    ->Vitest.expect
    ->Vitest.matches(expected("fight/main/murky-depths-160", 16000.0))
  })
}

module Sunbirds = {
  let fixture = load("p3n", p3nKdl, p3nSource)
  let see = (frame, atMs, id) => ability(frame, atMs, "Phoinix", id)
  let repeated = start => start->see(127000.0, "66A2")->see(135100.0, "66A2")
  let rebirth = "fight/rebirth"

  [
    section("fight/opening", 0.0, 127000.0),
    section("fight/sunbirds", 127000.0, 200000.0),
    section(rebirth, 200000.0, 369300.0),
    section("fight/rotation", 369300.0, Float.Constants.positiveInfinity),
  ]->Array.forEach(({id, origin, end}) =>
    Vitest.verify("P3N preserves the source schedule for " ++ id, () => {
      requireSource(fixture)
      let rows = rowsIn(fixture.rows, origin, end)->withoutWipe->withoutTransition(origin)
      schedule(fixture, id, origin, rows)
    })
  )

  Vitest.verify(
    "P3N exits a repeated Sunbird intermission or recovers on the first Flames of Undeath",
    () => {
      let waiting = idle(fixture)
      let first = see(pull(fixture), 127000.0, "66A2")
      let repeat = see(first, 135100.0, "66A2")
      equal(repeat.serial > first.serial, true)
      [see(repeat, 140000.0, "66A3"), see(waiting, 140000.0, "66A3")]->Array.forEach(frame => {
        let rows = forecastRows(frame, 25000.0, 20.0)
        predicted(rows, rebirth ++ "/dead-rebirth-2212", 21200.0)
        equal(rows->Array.every(row => row.eventId->String.startsWith(rebirth ++ "/")), true)
      })
      equal(see(waiting, 140000.0, "66A2").running, false)
    },
  )
  Vitest.verify("P3N re-enters the final rotation from Heat of Condemnation", () => {
    let rotation = see(pull(fixture), 369300.0, "66B2")
    let retry = see(rotation, 529000.0, "66B2")
    equal(retry.serial > rotation.serial, true)
    forecastRows(retry, 11000.0, 10.0)->predicted("fight/rotation/fledgling-flight-3785", 9200.0)
  })
  Vitest.verify("P3N recovers at Dead Rebirth when the earlier phase change was missed", () => {
    let pulled = pull(fixture)
    [idle(fixture), pulled, repeated(pulled)]->Array.forEach(frame => {
      let recovered = see(frame, 180000.0, "66A9")
      equal(recovered.phaseId, Some(rebirth))
      forecastRows(recovered, 15000.0, 10.0)->predicted(
        rebirth ++ "/left-cinderwing-right-cinderwing-2314",
        10200.0,
      )
    })
  })
}

module Undeath = {
  let fixture = load("p3s", p3sKdl, p3sSource)
  let undead = (frame, atMs) => ability(frame, atMs, "Phoinix", "66D6")
  let upcoming = frame => {
    let byId = TimelinePlan.byId(fixture.document)
    forecastRows(frame, 12000.0, 16.0)->Array.map(({eventId, remainingMs}) => (
      byId->Map.get(eventId)->Option.map(event => event.name),
      remainingMs,
    ))
  }
  let has = (frame, name, ms) =>
    equal(
      upcoming(frame)->Array.some(((event, remaining)) => event == Some(name) && remaining == ms),
      true,
    )

  Vitest.verify("P3S preserves visible rows, durations, and ordinary sync windows", () => {
    requireSource(fixture)
    schedule(fixture, "fight/main", 0.0, fixture.rows->withoutWipe)
  })
  Vitest.verify("P3S uses the two Flames of Undeath to reach the correct add schedule", () => {
    let first = undead(pull(fixture), 225000.0)
    has(first, "Blazing Rain", 300.0)
    has(first, "Joint Pyre", 3300.0)
    let second = undead(first, 279000.0)
    has(second, "--targetable--", 2000.0)
    equal(upcoming(second)->Array.some(((name, _)) => name == Some("Joint Pyre")), false)
  })
  Vitest.verify(
    "P3S opens the second Flames of Undeath sync one second after the first clock",
    () => {
      let first = undead(pull(fixture), 225000.0)
      let before = undead(first, 225999.0)
      has(before, "Joint Pyre", 2301.0)
      has(undead(before, 226000.0), "--targetable--", 2000.0)
    },
  )
  [true, false]->Array.forEach(observed =>
    Vitest.verify(
      "P3S uses the Dead Rebirth cast clock, pull observed=" ++ Bool.toString(observed),
      () => {
        let frame = observed ? pull(fixture) : idle(fixture)
        let recovered = cast(frame, 290000.0, "Phoinix", "66E4")
        equal(recovered.phaseId, Some("fight/main"))
        equal(upcoming(recovered), [(Some("Dead Rebirth"), 10000.0)])
      },
    )
  )
}

module Hesperos = {
  let normal = load("p4n", p4nKdl, p4nSource)
  let savage = load("p4s", p4sKdl, p4sSource)
  let boss = "Hesperos"
  let expandShift = (row: Source.sourceRow) =>
    switch row.signal {
    | Some(signal)
      if signal.fields->Dict.get("id")->Option.flatMap(ids => ids->Array.get(0)) ==
        Some("6A4[456]") =>
      let fields = signal.fields->Dict.copy
      fields->Dict.set("id", ["6A44", "6A45", "6A46"])
      {...row, signal: Some({...signal, fields})}
    | _ => row
    }
  Vitest.verify("P4N preserves fixed rows, all Pinax and Shift IDs, and the repeat window", () => {
    repeatSchedule(
      normal,
      normal.rows->withoutWipe->Array.map(expandShift),
      boss,
      "69CB",
      335900.0,
      502700.0,
      166800.0,
    )
  })
  Vitest.verify("P4N corrects the repeat with Setting the Scene and keeps Pinax unresolved", () => {
    let rotation = ability(pull(normal), 335900.0, boss, "69CB")
    let retry = ability(rotation, 506000.0, boss, "69CB")
    equal(retry.serial > rotation.serial, true)
    forecastRows(retry, 50000.0, 20.0)->predicted("fight/rotation/pinax-1-3684", 32500.0)
    equal(ability(idle(normal), 506000.0, boss, "69CB").running, false)
  })
  Vitest.verify("P4S retains both Hesperos schedules using the second boss's rebased clock", () => {
    requireSource(savage)
    schedule(
      savage,
      "fight/main",
      0.0,
      rowsIn(savage.rows->withoutWipe, Float.Constants.negativeInfinity, 1000000.0),
    )
    schedule(
      savage,
      "fight/acts",
      1000000.0,
      rowsIn(savage.rows, 1000000.0, Float.Constants.positiveInfinity),
    )
  })
  Vitest.verify("P4S moves from the door boss into the second fight on Searing Stream", () => {
    let frame = pull(savage)
    equal(frame.phaseId, Some("fight/main"))
    let second = cast(frame, 450000.0, boss, "6A2D")
    equal(second.phaseId, Some("fight/acts"))
    forecastRows(second, 10000.0, 10.0)->predicted("fight/acts/searing-stream-10160", 5000.0)
  })
}
