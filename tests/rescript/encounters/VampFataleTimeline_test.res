module F = DawntrailTimelineFixture
open F

let raid = load("r9s")
let check = (title, run) => F.check(raid.name, title, run)
let plan = F.document(raid)
let definitions = TimelinePlan.definitions(plan)
let hit = (frame, atMs, id) => ability(frame, atMs, "Vamp Fatale", id)
let cast = (frame, atMs) => F.cast(frame, atMs, "Vamp Fatale", "B373")
let timeline = frame => forecast(frame, 10000.0, 100)
let next = (frame, name) => byName(plan, name, timeline(frame))
let ending = Some("fight/ending")
let secondCell = Some("fight/second-cell")
let pulpingCast = Some("fight/pulping-cast")
let route = id => id == "B39C" ? "spread" : "amp"
let move = order => order == "spread" ? "B39C" : "B39D"
let cueCount = (frame: TimelineState.frame, id) =>
  frame.cues->Array.filter(cue => cue.eventId == id)->Array.length
let clocks = [
  clock("fight/opening", 0.0, 1.0, 407099.0),
  clock("fight/opening/ultrasonic-order/spread", 507100.0, 507101.0, 515000.0),
  clock("fight/opening/ultrasonic-order/amp", 607100.0, 607101.0, 615000.0),
  clock("fight/second-cell", 521100.0, 521100.0, 523900.0),
  clock("fight/second-cell/ultrasonic-order/spread", 729400.0, 729401.0, 737300.0),
  clock("fight/second-cell/ultrasonic-order/amp", 829400.0, 829401.0, 837300.0),
  clock("fight/ending", 842400.0, 838401.0, 1002300.0),
]
clocks->Array.forEach(clock =>
  check("preserves every actual source row, duration and exact sync in " ++ clock.id, () => {
    requireSource(raid)
    compareClock(raid, clock, _ => true)
  })
)
check("preserves hidden syncs on each actual clock and omits source preview copies", () => {
  equal(definitions->Array.length, 135)
  equal(rows(raid)->Array.filter(row => row.visible)->Array.length, 167)
  clocks->Array.forEach(clock => compareHidden(raid, clock))
  equal(definitions->Array.some(event => event.name->String.includes("?")), false)
})

[("B39C", "B39C"), ("B39C", "B39D"), ("B39D", "B39C"), ("B39D", "B39D")]->Array.forEach(((
  first,
  second,
)) =>
  check(
    "runs " ++ first ++ " / " ++ second ++ " through real-time joins to the 602.3-second enrage",
    () => {
      let firstOrder = hit(pull(raid), 407100.0, first)
      equal(firstOrder.phaseId, Some("fight/opening/ultrasonic-order/" ++ route(first)))
      let between = advance(firstOrder, 421100.0)
      equal(between.phaseId, secondCell)
      let secondOrder = hit(between, 429400.0, second)
      equal(secondOrder.phaseId, Some("fight/second-cell/ultrasonic-order/" ++ route(second)))
      let final = advance(secondOrder, 442400.0)
      equal(final.phaseId, ending)
      equal(final->forecast(200000.0, 200)->lastDelay, Some(159900.0))
      let enraged = advance(final, 602300.0)
      let last = lastCue(enraged)
      equal(last->Option.map(cue => cue.dueMs), Some(602300.0))
      equal(last->Option.flatMap(cueName(plan, ...)), Some("Finale Fatale (Enrage)"))
      equal(enraged.diagnostics, [])
    },
  )
)

check("replaces source preview copies with two independent alternative lanes per choice", () => {
  let first = pull(raid)->advance(400000.0)->project(18000.0, 100)
  equal(first.alternatives->Array.length, 2)
  let names = TimelinePlan.byId(plan)
  let alternatives =
    first.alternatives->Array.map(option =>
      option.rows->Array.map(row => names->Map.get(row.eventId)->Option.map(event => event.name))
    )
  equal(
    alternatives,
    [
      [
        "Ultrasonic Spread (Healer)",
        "Ultrasonic Spread (DPS)",
        "Ultrasonic Spread (Tank)",
        "Ultrasonic Amp",
      ],
      [
        "Ultrasonic Amp",
        "Ultrasonic Spread (Healer)",
        "Ultrasonic Spread (DPS)",
        "Ultrasonic Spread (Tank)",
      ],
    ],
  )
  let missing = pull(raid)->advance(421100.0)
  equal(missing.phaseId, secondCell)
  equal(missing.diagnostics, [])
  let second = project(missing, 22000.0, 100)
  equal(second.alternatives->Array.length, 2)
  equal(advance(missing, 442400.0).phaseId, ending)
})
check("uses the source late join and broad Undead Deathmatch recovery windows", () => {
  let late = pull(raid)->advance(429400.0)->cast(439400.0)
  equal(late.phaseId, pulpingCast)
  equal(late->timeline->firstDelay, Some(4000.0))
  equal(hit(pull(raid), 450400.0, "B3A0")->next("Bloody Bondage"), Some(1200.0))
})
check("wipes all clocks, selections and projected alternatives before the next pull", () => {
  let wiped = hit(pull(raid), 407100.0, "B39C")->wipe(408000.0)
  equal(forecast(wiped, 600000.0, 200), [])
  equal(combat(wiped, 410000.0).phaseId, Some("fight/opening"))
})
[
  ("--middle--", "--중앙--"),
  ("--targetable--", "--타겟 가능--"),
  ("--untargetable--", "--타겟 불가능--"),
  ("Ultrasonic Spread (Healer)", "확산 음파 (힐러)"),
]->Array.forEach(((name, expected)) =>
  check("renders the source Korean common replacement for " ++ name, () => {
    let locale = ContentRuntime.createContentI18n("ko", registryEntry(raid.name).catalogs)
    equal(translatedText(locale, name, None), Some(expected))
  })
)

[("spread", "spread"), ("spread", "amp"), ("amp", "spread"), ("amp", "amp")]->Array.forEach(((
  first,
  second,
)) =>
  check("emits the 127 authored occurrences for " ++ first ++ " / " ++ second, () => {
    let routes = [
      ("fight/opening", 0.0),
      ("fight/opening/ultrasonic-order/" ++ first, 407100.0),
      ("fight/second-cell", 421100.0),
      ("fight/second-cell/ultrasonic-order/" ++ second, 429400.0),
      ("fight/ending", 442400.0),
    ]
    let expected =
      routes->Array.flatMap(
        ((id, base)) =>
          TimelineFixture.ownedEvents(id, definitions)->Array.map(
            (event): cue => {eventId: event.id, dueMs: event.atMs +. base},
          ),
      )
    equal(expected->Array.length, 127)
    let times =
      expected
      ->Array.map(cue => cue.dueMs)
      ->Array.concat([407100.0, 421100.0, 429400.0, 442400.0])
      ->Set.fromArray
      ->Set.values
      ->Array.fromIterator
      ->Array.toSorted(Float.compare)
    let actual = []
    let final = times->Array.reduce(
      pull(raid),
      (frame, atMs) => {
        let next = switch atMs {
        | 407100.0 => hit(frame, atMs, move(first))
        | 429400.0 => hit(frame, atMs, move(second))
        | _ => advance(frame, atMs)
        }
        next.cues->Array.forEach(
          (cue: TimelineState.cue) => {
            actual->Array.push(({eventId: cue.eventId, dueMs: cue.dueMs}: F.cue))->ignore
          },
        )
        next
      },
    )
    let ordered = rows =>
      rows->Array.toSorted(
        (left: cue, right) => {
          let time = Float.compare(left.dueMs, right.dueMs)
          left.dueMs == right.dueMs ? String.compare(left.eventId, right.eventId) : time
        },
      )
    equal(ordered(actual), ordered(expected))
    equal(final.diagnostics, [])
  })
)

[417400.0, 417499.0]->Array.forEach(atMs =>
  check("retains the first order's final Amp sync at " ++ Float.toString(atMs), () => {
    let corrected = hit(pull(raid), 407100.0, "B39C")->hit(atMs, "B39F")
    equal(next(corrected, "Hell in a Cell"), Some(6100.0))
    equal(corrected.diagnostics, [])
  })
)
[
  ("B39D", "B39C", 438700.0, 5900.0),
  ("B39D", "B39C", 438999.0, 5900.0),
  ("B39C", "B39D", 438999.0, 5900.0),
  ("B39C", "B39F", 439799.0, 5100.0),
]->Array.forEach(((order, id, atMs, delay)) =>
  check(
    "retains the second " ++ order ++ " order's late " ++ id ++ " sync at " ++ Float.toString(atMs),
    () => {
      let corrected = hit(pull(raid), 429400.0, order)->hit(atMs, id)
      equal(next(corrected, "Pulping Pulse"), Some(delay))
      equal(corrected.diagnostics, [])
    },
  )
)
[
  (407100.0, "B39C", "B39F", 417500.0, "Hell in a Cell", 3600.0),
  (429400.0, "B39D", "B39C", 439000.0, "Pulping Pulse", 3400.0),
  (429400.0, "B39C", "B39F", 439800.0, "Pulping Pulse", 2600.0),
]->Array.forEach(((selectedAt, order, id, atMs, name, delay)) =>
  check(
    "keeps the source's exclusive window end for order " ++
    order ++
    " / " ++
    id ++
    " at " ++
    Float.toString(atMs),
    () => {
      let outside = hit(pull(raid), selectedAt, order)->hit(atMs, id)
      equal(next(outside, name), Some(delay))
    },
  )
)
[None, Some("B39C")]->Array.forEach(order =>
  check(
    "retains observed cast recovery and ignores duplicate cast lines after " ++
    order->Option.getOr("no order"),
    () => {
      let selected = switch order {
      | Some(id) => hit(pull(raid), 429400.0, id)
      | None => pull(raid)->advance(429400.0)
      }
      let observed = cast(selected, 439400.0)
      equal(observed.phaseId, pulpingCast)
      let duplicate = cast(observed, 439800.0)
      equal(next(duplicate, "Pulping Pulse"), Some(3600.0))
      let final = advance(duplicate, 443400.0)
      equal(final.phaseId, ending)
      equal(cueCount(final, "fight/ending/pulping-pulse-1"), 1)
      equal(final.diagnostics, [])
    },
  )
)
check("keeps the selected Amp route on its source clock until the Pulping Pulse hit", () => {
  let observed = hit(pull(raid), 429400.0, "B39D")->cast(439400.0)
  equal(observed.phaseId, Some("fight/second-cell/ultrasonic-order/amp"))
  equal(observed->timeline->bySuffix("fight/ending/pulping-pulse-1"), Some(3000.0))
  let executed = hit(observed, 443400.0, "B373")
  equal(executed.phaseId, ending)
  equal(executed->timeline->bySuffix("fight/ending/pulping-pulse-2"), Some(4000.0))
})
[418600.0, 421100.0, 423599.0]->Array.forEach(atMs =>
  check(
    "accepts the observed first join throughout the source Hell in a Cell window at " ++
    Float.toString(atMs),
    () => {
      let entered = hit(pull(raid), 407100.0, "B39C")->hit(atMs, "B395")
      equal(entered.phaseId, secondCell)
      equal(next(entered, "--cell x4--"), Some(2800.0))
      equal(cueCount(entered, "fight/second-cell/hell-in-a-cell"), 1)
    },
  )
)
