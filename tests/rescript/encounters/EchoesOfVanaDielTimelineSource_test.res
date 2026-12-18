module F = TimelineFixture
module S = TimelineSourceParity
open F

@module("#src/content/encounters/07-dt/alliance/jeuno-first-walk/timeline.kdl?raw")
external jeunoKdl: string = "default"
@module("$project/tests/fixtures/cactbot/jeuno-first-walk.txt?raw")
external jeunoSource: string = "default"
@module("#src/content/encounters/07-dt/alliance/windurst-third-walk/timeline.kdl?raw")
external windurstKdl: string = "default"
@module("$project/tests/fixtures/cactbot/windurst-third-walk.txt?raw")
external windurstSource: string = "default"

let at = (fixture, atMs) => fixture.rows->Array.find(row => row.atMs == atMs)->Option.getOrThrow
let hasTarget = (row: S.sourceRow, target) =>
  row.jump->Option.mapOr(false, jump => jump.target === EncounterCompiler.unknown(target))
let isJump = (row: S.sourceRow) => row.jump->Option.mapOr(false, jump => jump.kind == "jump")
let nonSystem = (row: S.sourceRow) =>
  !row.visible && row.signal->Option.mapOr(false, signal => signal.kind != "SystemLogMessage")
let compareEvent = (event: TimelineScopes.event, offset, sync): S.comparedRow => {
  name: event.name,
  atMs: event.atMs +. offset,
  durationMs: event.durationMs,
  syncs: event.syncs->Array.map(sync),
}
let sourceEvent = (row: S.sourceRow, offset, sync): S.comparedRow => {
  name: row.name,
  atMs: row.atMs -. offset,
  durationMs: row.durationMs,
  syncs: sync(row),
}
let shiftSync = (signal: S.comparedSignal, offset) => {
  ...signal,
  atMs: Some(signal.atMs->Option.getOr(0.0) +. offset),
}

module Jeuno = {
  let fixture = load("jeuno-first-walk", jeunoKdl, jeunoSource)
  let definitions = TimelinePlan.definitions(fixture.document)
  let sections = [
    section("prishe/arena", 10000000.0, 10217399.0),
    section("prishe/banishga", 11000000.0, 11157799.0),
    section("prishe/banish-storm", 12000000.0, 12110199.0),
    section("prishe/banishga-iv", 13000000.0, 13115699.0),
    section("fafnir/arena", 20000000.0, 20268699.0),
    section("fafnir/rotation", 20268700.0, 20440999.0),
    section("ark-angels/arena", 30000000.0, 30325699.0),
    section("ark-angels/rotation", 30325700.0, 30577599.0),
    section("shadow-lord/arena", 40000000.0, 40256699.0),
    section("shadow-lord/rotation", 40256700.0, 40564099.0),
  ]
  let within = (section, row: S.sourceRow) => row.atMs >= section.origin && row.atMs <= section.end

  // Source opening recovery windows include the virtual boss offset.
  let local = (row, origin) =>
    S.sourceSignals(row, origin)->Array.map(signal =>
      signal.beforeMs >= 10000000.0 ? {...signal, beforeMs: signal.beforeMs -. origin} : signal
    )
  sections->Array.forEach(section =>
    Vitest.verify("Jeuno preserves source rows and syncs in " ++ section.id, () => {
      let rows = fixture.rows->Array.filter(within(section, ...))
      let expected =
        rows
        ->Array.filter(row => row.visible)
        ->Array.map(
          row => sourceEvent(row, section.origin, signal => local(signal, section.origin)),
        )
      let actual =
        ownedEvents(section.id, definitions)->Array.map(
          event => compareEvent(event, 0.0, S.authoredSignal),
        )
      equal(actual, expected)
      let hidden =
        rows
        ->Array.filter(row => nonSystem(row) && row.jump->Option.isNone)
        ->Array.flatMap(signal => local(signal, section.origin))
      equal(
        phase(fixture, section.id).syncs->Array.map(sync => S.authoredSignal(sync.signal)),
        hidden,
      )
    })
  )
  [
    ("fafnir/rotation", 20268700.0, 20441000.0),
    ("ark-angels/rotation", 30325700.0, 30577600.0),
    ("shadow-lord/rotation", 40256700.0, 40564100.0),
  ]->Array.forEach(((id, origin, restart)) =>
    Vitest.verify("Jeuno preserves observed loop correction in " ++ id, () => {
      let enter = phase(fixture, id).enter->Array.filter(signal => signal.from == Some(id))
      equal(enter->Array.map(S.authoredSignal), S.sourceSignals(at(fixture, restart), origin))
    })
  )
  sections
  ->Array.slice(~start=0, ~end=4)
  ->Array.forEach(section =>
    Vitest.verify("Jeuno preserves all three branch selection windows in " ++ section.id, () => {
      [
        ("banishga", "banishgaBlock"),
        ("banish-storm", "banishStormBlock"),
        ("banishga-iv", "banishgaIVBlock"),
      ]->Array.forEach(
        ((option, jump)) => {
          let original =
            fixture.rows
            ->Array.find(
              row =>
                row.atMs >= section.origin &&
                row.atMs < section.origin +. 1000000.0 &&
                hasTarget(row, jump),
            )
            ->Option.getOrThrow
          let actual = phase(fixture, section.id ++ "/next/" ++ option)
          let expected =
            S.sourceSignals(original, section.origin)->Array.map(
              signal => {...signal, beforeMs: 20000.0, afterMs: Some(20000.0)},
            )
          equal(actual.enter->Array.map(S.authoredSignal), expected)
        },
      )
    })
  )
  Vitest.verify("Jeuno accounts for every visible source row and authored row", () => {
    requireSource(fixture)
    let visible = fixture.rows->Array.filter(row => row.visible)
    equal(visible->Array.length, 344)
    let outside =
      visible->Array.filter(row => !(sections->Array.some(section => within(section, row))))
    equal(outside->Array.filter(isJump)->Array.length, 12)
    equal(
      outside->Array.filter(row => !isJump(row))->Array.map(row => (row.atMs, row.name)),
      [(20441000.0, "Horrid Roar (puddles)"), (30577600.0, "--MR jump--")],
    )
    equal(definitions->Array.length, 342)
  })
}

module Windurst = {
  let fixture = load("windurst-third-walk", windurstKdl, windurstSource)
  let definitions = TimelinePlan.definitions(fixture.document)
  let parsed = TimelineParser.parseTimeline({
    path: "windurst-third-walk.txt",
    source: windurstSource,
  })
  let sections = [
    ("shantotto", 1000000.0, 195900.0, 136300.0),
    ("alexander", 2000000.0, 279100.0, 145300.0),
    ("promathia", 3000000.0, 324300.0, 148700.0),
    ("king", 4000000.0, 339400.0, 157000.0),
  ]
  let within = (base, row: S.sourceRow) => row.atMs >= base && row.atMs < base +. 1000000.0

  sections->Array.forEach(((boss, base, loopStart, period)) => {
    Vitest.verify("Windurst preserves source rows in " ++ boss, () => {
      let source =
        fixture.rows->Array.filter(
          row => row.visible && within(base, row) && row.atMs != 2426800.0 && row.atMs != 4498900.0,
        )

      // The row after Shantotto's jump is the next execution of Aero Dynamics.
      if boss == "shantotto" {
        let aero = at(fixture, 1188400.0)
        source->Array.push({...aero, atMs: aero.atMs +. period})
      }
      let expected =
        source->Array.map(
          row =>
            sourceEvent(
              row,
              base,
              row =>
                S.sourceSignals(row, base)->Array.map(
                  signal =>
                    signal.beforeMs >= base
                      ? {...signal, beforeMs: signal.beforeMs -. base}
                      : signal,
                ),
            ),
        )
      let authored =
        definitions
        ->Array.filter(event => event.id->String.startsWith(boss ++ "/"))
        ->Array.map(
          event => {
            let offset = event.id->String.includes("/loop/") ? loopStart : 0.0
            compareEvent(event, offset, sync => S.authoredSignal(sync)->shiftSync(offset))
          },
        )
      equal(authored, expected)
    })
    Vitest.verify("Windurst preserves hidden synchronization in " ++ boss, () => {
      let arena = phase(fixture, boss ++ "/arena")
      let loop = arena.loops->Array.get(0)->Option.getOrThrow
      let expected =
        fixture.rows
        ->Array.filter(row => nonSystem(row) && within(base, row))
        ->Array.flatMap(row => S.sourceSignals(row, base))
      let authored = arena.syncs->Array.map(sync => S.authoredSignal(sync.signal)->shiftSync(0.0))
      let rotation =
        loop.loopSyncs->Array.map(sync => S.authoredSignal(sync.signal)->shiftSync(loopStart))
      equal(authored->Array.concat(rotation), expected)
      equal(loop.everyMs, period)
      let name = boss ++ "-loop"
      let label =
        parsed.rows
        ->Array.findMap(
          row =>
            switch row {
            | Marker(label) if label.name == name => Some(label.atMs)
            | _ => None
            },
        )
        ->Option.getOrThrow
      let jump = fixture.rows->Array.find(row => hasTarget(row, name))->Option.getOrThrow
      equal(jump.atMs -. label, period)
    })
  })
  Vitest.verify(
    "Windurst accounts for all source rows and the rotated loop boundary aliases",
    () => {
      requireSource(fixture)
      equal(fixture.rows->Array.filter(row => row.visible)->Array.length, 250)
      equal(definitions->Array.length, 249)
      [(2426800.0, 2281600.0), (4498900.0, 4342000.0)]->Array.forEach(((boundary, first)) => {
        let ending = at(fixture, boundary)
        let opening = at(fixture, first)
        equal(ending.signal, opening.signal)
        equal(ending.name, opening.name)
      })
    },
  )
}
