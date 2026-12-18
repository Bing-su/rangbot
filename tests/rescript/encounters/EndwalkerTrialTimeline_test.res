open TimelineFixture

@module("#src/content/encounters/06-ew/trials/zodiark/timeline.kdl?raw")
external zodiarkKdl: string = "default"
@module("$project/tests/fixtures/cactbot/zodiark.txt?raw")
external zodiarkSource: string = "default"
let zodiark = load("zodiark", zodiarkKdl, zodiarkSource)

@module("#src/content/encounters/06-ew/trials/zodiark-ex/timeline.kdl?raw")
external zodiarkExKdl: string = "default"
@module("$project/tests/fixtures/cactbot/zodiark-ex.txt?raw")
external zodiarkExSource: string = "default"
let zodiarkEx = load("zodiark-ex", zodiarkExKdl, zodiarkExSource)

@module("#src/content/encounters/06-ew/trials/hydaelyn/timeline.kdl?raw")
external hydaelynKdl: string = "default"
@module("$project/tests/fixtures/cactbot/hydaelyn.txt?raw")
external hydaelynSource: string = "default"
let hydaelyn = load("hydaelyn", hydaelynKdl, hydaelynSource)

@module("#src/content/encounters/06-ew/trials/endsinger/timeline.kdl?raw")
external endsingerKdl: string = "default"
@module("$project/tests/fixtures/cactbot/endsinger.txt?raw")
external endsingerSource: string = "default"
let endsinger = load("endsinger", endsingerKdl, endsingerSource)

let matches = (actual, expected) => actual->Vitest.expect->Vitest.matches(expected)

module Zodiark = {
  let fixture = zodiark
  let boss = "Zodiark"
  let trimorphos = (frame, atMs) => cast(frame, atMs, boss, "67C2")

  Vitest.verify("preserves Zodiark's source rows, windows and conditional repeat", () => {
    requireSource(fixture)
    let rows = withoutWipe(fixture.rows)
    let (opening, rotation) = (
      phases(fixture)[0]->Option.getOrThrow,
      phases(fixture)[1]->Option.getOrThrow,
    )
    Source.scheduleMatches(rowsIn(rows, 0.0, 479000.0), Source.phaseBody(opening), 0.0)
    let rotationRows =
      rowsIn(rows, 479000.0, Float.Constants.positiveInfinity)->withoutTransition(479000.0)
    Source.scheduleMatches(rotationRows, Source.phaseBody(rotation), 479000.0)
    equal(
      rotation.enter->Array.map(Source.authoredSignal),
      [
        {
          "kind": "StartsUsing",
          "fields": {"id": ["67C2"], "source": [boss]},
          "atMs": 479000,
          "beforeMs": 2500,
          "afterMs": 2500,
        },
        {
          "kind": "StartsUsing",
          "fields": {"id": ["67C2"], "source": [boss]},
          "atMs": 114500,
          "beforeMs": 50000,
          "afterMs": 50000,
        },
      ],
    )
  })

  Vitest.verify(
    "can recover at Complete Control while rejecting an ambiguous late Trimorphos",
    () => {
      let waiting = idle(fixture)
      equal(trimorphos(waiting, 100.0).running, false)
      let recovered = cast(waiting, 120.0, boss, "6734")
      predicted(forecastRows(recovered, 6000.0, 8.0), "fight/opening/complete-control-1496", 5000.0)
      let ended = observe(recovered, 220.0, "InCombat", Dict.fromArray([("isGameLeaving", "1")]))
      equal(ended.running, false)
      let restarted = combat(ended, 500.0)
      predicted(forecastRows(restarted, 13000.0, 8.0), "fight/opening/kokytos-111", 11100.0)
    },
  )

  Vitest.verify(
    "uses the late Trimorphos observation once and keeps the source tail if it is missed",
    () => {
      let rotation = trimorphos(pull(fixture), 479000.0)
      let withoutRepeat = advance(rotation, 593600.0)
      let tail = forecastRows(withoutRepeat, 45000.0, 12.0)
      matches(
        tail[tail->Array.length - 1],
        {"eventId": "fight/rotation/algedon-6320", "remainingMs": 38400},
      )
      let repeated = trimorphos(rotation, 595000.0)
      let duplicate = trimorphos(repeated, 595050.0)
      equal(duplicate.serial, repeated.serial)
      predicted(forecastRows(duplicate, 60000.0, 20.0), "fight/rotation/algedon-5175", 38450.0)
    },
  )
}

module ZodiarkExtreme = {
  let fixture = zodiarkEx
  let adds = (frame, id) => ability(frame, 214400.0, "Zodiark", id)
  let forecast = frame => forecastRows(frame, 12000.0, 8.0)
  let rowTimes = frame => forecast(frame)->Array.map(row => (row.eventId, row.remainingMs))

  Vitest.verify("retains the source rows and sync windows", () => {
    requireSource(fixture)
    schedule(fixture, "fight/main", 0.0, withoutWipe(fixture.rows))
  })

  Vitest.verify("keeps the opening forecast and stops it on the source wipe signal", () => {
    let opening = pull(fixture)
    equal(opening.phaseId, Some("fight/main"))
    predicted(forecast(opening), "fight/main/kokytos-108", 10800.0)
    let wiped = wipe(opening, 5000.0)
    equal(wiped.running, false)
    equal(forecast(wiped), [])
  })

  Vitest.verify("advances to the successful adds clock only on the success observation", () => {
    let opening = pull(fixture)
    let failed = adds(opening, "67E8")
    predicted(forecast(failed), "fight/main/apomnemoneumata-2259", 11500.0)
    let cleared = adds(opening, "67E9")
    equal(cleared.phaseId, Some("fight/main"))
    equal(rowTimes(cleared), [("fight/main/apomnemoneumata-3259", 11500.0)])
  })

  Vitest.verify(
    "uses the unique successful adds observation to recover after a missed pull",
    () => {
      let waiting = idle(fixture)
      equal(adds(waiting, "67E8").running, false)
      let recovered = adds(waiting, "67E9")
      equal(recovered.phaseId, Some("fight/main"))
      equal(rowTimes(recovered), [("fight/main/apomnemoneumata-3259", 11500.0)])
    },
  )
}

module Hydaelyn = {
  let fixture = hydaelyn
  let boss = "Hydaelyn"
  let hit = (frame, atMs, id) => ability(frame, atMs, boss, id)
  let lightwaveCast = (frame, atMs) => cast(frame, atMs, boss, "6693")
  let rows = (frame, horizon) => forecastRows(frame, horizon, 30.0)

  Vitest.verify("resumes Exodus at the second hit after missing the first", () => {
    let crystals = hit(idle(fixture), 165000.0, "65D3")
    let exodus = hit(crystals, 271800.0, "65D2")
    equal(exodus.phaseId, Some("final/exodus"))
    predicted(rows(exodus, 6000.0), "final/exodus/targetable-10200", 5200.0)
  })

  [("StartsUsing", 4000.0), ("Ability", 0.0)]->Array.forEach(((kind, remainingMs)) => {
    Vitest.verify(`recovers Lightwave from crystals on ${kind} after missing Exodus`, () => {
      let crystals = hit(idle(fixture), 165000.0, "65D3")
      let lightwave = action(crystals, 430000.0, kind, boss, "6693")
      equal(lightwave.phaseId, Some("final/lightwave"))
      predicted(rows(lightwave, 4500.0), "final/lightwave/lightwave-31958", remainingMs)
    })
  })

  ["unobserved", "65C7", "65C8"]->Array.forEach(branch => {
    Vitest.verify(
      `recovers the shared Lightwave schedule after the ${branch} final branch without a join signal`,
      () => {
        let exodus = hit(idle(fixture), 1000.0, "65BB")
        let waiting = branch == "unobserved" ? exodus : hit(exodus, 50100.0, branch)
        let lightwave = lightwaveCast(waiting, 192900.0)
        equal(lightwave.phaseId, Some("final/lightwave"))
        predicted(rows(lightwave, 13000.0), "final/lightwave/echoes-32039", 12100.0)
      },
    )
  })

  Vitest.verify(
    "aligns the source intermission and common final-phase clocks to real observations",
    () => {
      requireSource(fixture)
      let crystals = fixture.rows->Array.filter(row => row.atMs > 804400.0 && row.atMs < 1000000.0)
      schedule(fixture, "intermission/crystals", 804400.0, crystals)
      let convergence = rowsIn(fixture.rows, 3147200.0, 3191800.0)->withoutEntry(3147200.0)
      schedule(fixture, "final/convergence", 3147200.0, convergence)
    },
  )

  [
    ("65C8", "mousa-s-scorn-2295", "magos-s-radiance-3295"),
    ("65C7", "magos-s-radiance-3295", "mousa-s-scorn-2295"),
  ]->Array.forEach(((selectedAbility, selected, unselected)) => {
    Vitest.verify(
      `projects the selected opening after ${selectedAbility} and lets Adds override it`,
      () => {
        let choice = hit(pull(fixture), 120400.0, selectedAbility)
        let visible = rows(choice, 13000.0)
        equal(visible->Array.some(row => row.eventId->String.endsWith(selected)), true)
        equal(visible->Array.some(row => row.eventId->String.endsWith(unselected)), false)
        let crystals = hit(choice, 145000.0, "65D3")
        predicted(rows(crystals, 9000.0), "intermission/crystals/targetable-8124", 8000.0)
      },
    )
  })

  [("65C7", "659E", 98200.0), ("65C8", "659C", 98100.0)]->Array.forEach(((
    selectedAbility,
    join,
    elapsed,
  )) => {
    Vitest.verify(
      `joins the ${selectedAbility} final route at crystallize and repeats Lightwave after the source cast`,
      () => {
        let exodus = hit(idle(fixture), 1000.0, "65BB")
        let choice = hit(exodus, 50100.0, selectedAbility)
        let commonAt = 50100.0 +. elapsed
        let common = hit(choice, commonAt, join)
        predicted(rows(common, 9000.0), "final/convergence/dawn-mantle-31552", 8000.0)
        let firstCast = lightwaveCast(common, commonAt +. 44600.0)
        let second = lightwaveCast(firstCast, commonAt +. 100000.0)
        predicted(rows(second, 4500.0), "final/lightwave/lightwave-31958", 4000.0)
      },
    )
  })

  Vitest.verify("keeps the final order unresolved if no distinguishing branch is seen", () => {
    let exodus = hit(idle(fixture), 1000.0, "65BB")
    let unresolved = advance(exodus, 49000.0)
    let possible = project(unresolved, 35000.0, 30.0)
    equal(possible.alternatives->Array.length, 2)
    let ids =
      possible.alternatives->Array.flatMap(branch => branch.rows)->Array.map(row => row.eventId)
    equal(ids->Array.includes("final/exodus/order/circle-first/highest-holy-20491"), true)
    equal(ids->Array.includes("final/exodus/order/parhelion-first/anthelion-30491"), true)
    let wiped = wipe(unresolved, 50000.0)
    equal(wiped.running, false)
    equal(rows(wiped, 35000.0), [])
  })
}

module Endsinger = {
  let fixture = endsinger
  let boss = "The Endsinger"
  let rows = (frame, horizon) => forecastRows(frame, horizon, 20.0)
  let countdown = (frame, atMs) =>
    observe(frame, atMs, "BattleTalk2", Dict.fromArray([("instanceContentTextId", "7552")]))
  let ultimateFate = (frame, atMs) => ability(frame, atMs, boss, "6B59")
  let planetes = () => ability(idle(fixture), 100.0, boss, "6B58")

  Vitest.verify("preserves the opening and Telomania row timing from the source", () => {
    requireSource(fixture)
    let events = withoutWipe(fixture.rows)
    schedule(fixture, "opening/elegeia", 0.0, events->Array.filter(row => row.atMs < 1000000.0))
    let finale =
      rowsIn(events, 2099300.0, Float.Constants.positiveInfinity)->withoutTransition(2099300.0)
    schedule(fixture, "final/telomania", 2099300.0, finale)
  })

  Vitest.verify(
    "switches from the add repeat to the countdown when the announcement arrives",
    () => {
      let first = ability(planetes(), 67900.0, "Kakodaimon", "665B")
      let repeat = ability(first, 79000.0, "Kakodaimon", "665B")
      equal(repeat.serial > first.serial, true)
      let announced = countdown(repeat, 80000.0)
      let upcoming = rows(announced, 20000.0)
      predicted(upcoming, "intermission/ultimate-fate/ultimate-fate-12122", 12200.0)
      equal(upcoming->Array.some(row => row.eventId->String.includes("katastrophe")), false)
      let final = ability(announced, 100000.0, boss, "6B5B")
      predicted(rows(final, 90000.0), "final/fatalism/telos-20861", 86100.0)
    },
  )

  Vitest.verify("recovers the end of the intermission when its countdown was missed", () => {
    let fate = ultimateFate(planetes(), 10000.0)
    predicted(rows(fate, 7000.0), "intermission/ultimate-fate/targetable-12189", 6700.0)
  })

  [("BattleTalk2", countdown, 18900.0), ("Ability", ultimateFate, 6700.0)]->Array.forEach(((
    kind,
    recover,
    remainingMs,
  )) => {
    Vitest.verify(`recovers from the opening on ${kind} when Planetes was missed`, () => {
      let fate = recover(combat(idle(fixture), 100.0), 300000.0)
      equal(fate.phaseId, Some("intermission/ultimate-fate"))
      predicted(rows(fate, 20000.0), "intermission/ultimate-fate/targetable-12189", remainingMs)
    })
  })
}
