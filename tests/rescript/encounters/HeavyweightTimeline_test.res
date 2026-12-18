module F = DawntrailTimelineFixture
open F

module R9N = {
  let raid = load("r9n")
  let check = (title, run) => F.check(raid.name, title, run)
  let signal = (frame, atMs, kind, id, ~actor="Vamp Fatale") => action(frame, atMs, kind, actor, id)
  let remaining = (frame, suffix) => forecast(frame, 30000.0, 60)->bySuffix(suffix)
  check("preserves every visible source row, duration and synchronization window", () => {
    requireSource(raid)
    compareSource(raid, visibleWithoutJump, event =>
      switch event.id->String.split("/")->Array.get(1) {
      | Some("coffinmaker") => 110700.0
      | Some("return") => 294100.0
      | Some("final-cycle") => 483000.0
      | _ => 0.0
      }
    )
  })
  check("forecasts the Coffinmaker loop and exits at the observed Screech", () => {
    let opening = pull(raid)
    equal(signal(opening, 55000.0, "StartsUsing", "B333").phaseId, Some("fight/opening"))
    let approaching = advance(opening, 120700.0)
    equal(remaining(approaching, "coffinfiller-1152"), Some(5500.0))
    let nominal = advance(approaching, 121700.0)
    equal(remaining(nominal, "coffinfiller-1152"), Some(4500.0))
    let loop = signal(nominal, 122100.0, "StartsUsing", "B338", ~actor="Coffinmaker")
    equal(loop.phaseId, Some("fight/coffinmaker"))
    equal(remaining(loop, "coffinfiller-1152"), Some(4500.0))
    let returned = signal(loop, 127000.0, "StartsUsing", "B333")
    equal(returned.phaseId, Some("fight/return"))
    equal(remaining(returned, "sadistic-screech-3000"), Some(5900.0))
  })
  check("forecasts the final cycle repeat and corrects on its center move", () => {
    let returned = signal(pull(raid), 127000.0, "StartsUsing", "B333")
    let approaching = advance(returned, 501100.0)
    equal(remaining(approaching, "half-moon-4911"), Some(9100.0))
    let nominal = advance(approaching, 502100.0)
    equal(remaining(nominal, "half-moon-4911"), Some(8100.0))
    let repeated = signal(nominal, 502400.0, "Ability", "B332")
    equal(repeated.phaseId, Some("fight/final-cycle"))
    equal(remaining(repeated, "half-moon-4911"), Some(8100.0))
  })
  [
    ("B35B", "opening", "middle-551", 5200.0),
    ("B342", "return", "pulping-pulse-3393", 6000.0),
  ]->Array.forEach(((id, phase, next, delay)) =>
    check("recovers directly on " ++ id, () => {
      let frame = signal(idle(raid), 1000.0, "Ability", id)
      equal(frame.phaseId, Some("fight/" ++ phase))
      equal(remaining(frame, next), Some(delay))
    })
  )
}

module R10S = {
  let raid = load("r10s")
  let check = (title, run) => F.check(raid.name, title, run)
  let definitions = definitions(raid)
  let name = id => definitions->Array.find(event => event.id == id)->Option.map(event => event.name)
  check(
    "preserves all 149 visible source rows, including durations and exact sync conditions",
    () => {
      requireSource(raid)
      let sourceRows = rows(raid)->Array.filter(row => row.visible)
      equal(sourceRows->Array.length, 149)
      equal(
        definitions->Array.map(event => authoredEvent(event, 0.0)),
        sourceRows->Array.map(sourceEvent),
      )
    },
  )
  check(
    "retains all 16 hidden source anchors without turning commented examples into syncs",
    () => {
      let expected =
        rows(raid)
        ->Array.filter(row =>
          normalSync(row) && row.signal->Option.mapOr(false, signal => signal.kind != "InCombat")
        )
        ->Array.flatMap(sourceSync)
      equal(expected->Array.length, 16)
      let authored =
        TimelineFixture.phases(raid.timeline)->Array.flatMap(phase =>
          phase.syncs->Array.map(sync => authoredSync(sync.signal, 0.0))
        )
      equal(authored, expected)
    },
  )
  check("runs the whole fixed schedule to enrage without virtual waiting", () => {
    let frame = pull(raid)->advance(596400.0)
    equal(frame.cues->Array.length, 149)
    equal(frame.cues->Array.map(cue => cue.eventId)->Set.fromArray->Set.size, 149)
    let final = frame.cues->Array.get(148)
    equal(final->Option.map(cue => cue.dueMs), Some(596400.0))
    equal(final->Option.flatMap(cue => name(cue.eventId)), Some("Over the Falls (enrage)"))
    equal(frame.diagnostics, [])
  })
  check("corrects later predictions using the observed Spectacular anchor", () => {
    let corrected = pull(raid)->ability(161900.0, "Red Hot", "B5D9")
    let next =
      corrected
      ->forecast(10000.0, 100)
      ->Array.find(row => name(row.eventId) == Some("Xtreme Spectacular (line)"))
    equal(next->Option.map(row => row.remainingMs), Some(7800.0))
    equal(corrected.diagnostics, [])
  })
  check("clears the schedule on wipe and starts at zero on the next pull", () => {
    let wiped = pull(raid)->advance(300000.0)->wipe(300100.0)
    equal(forecast(wiped, 600000.0, 200), [])
    equal(wiped->combat(310000.0)->forecast(20000.0, 100)->firstDelay, Some(14600.0))
  })
  [
    ("--north--", "--북쪽--", 1),
    ("--west--", "--서쪽--", 1),
    ("--targetable--", "--타겟 가능--", 6),
    ("--untargetable--", "--타겟 불가능--", 5),
  ]->Array.forEach(((name, expected, count)) =>
    check("renders the source common translation for " ++ name ++ " in every occurrence", () => {
      let locale = ContentRuntime.createContentI18n("ko", registryEntry(raid.name).catalogs)
      let occurrences = definitions->Array.filter(event => event.name == name)
      equal(occurrences->Array.length, count)
      occurrences->Array.forEach(
        event => {
          equal(translatedText(locale, event.name, None), Some(expected))
          equal(translatedText(locale, event.name, Some("en")), Some(name))
        },
      )
    })
  )
}
