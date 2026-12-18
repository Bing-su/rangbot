module Source = TimelineSourceParity
module Runtime = TimelineState
type raid = {
  name: string,
  rows: array<Source.sourceRow>,
  diagnostics: array<unknown>,
  document: Source.document,
}
type projected = {eventId: string, remainingMs: float}
type section = {id: string, start: float, stop: float}
type loopWindow = {startMs: float, everyMs: float}

let sources: dict<string> = %raw(
  "import.meta.glob('/tests/fixtures/cactbot/{r1n,r1s,r2s,r3s,r5s,r6s,r7s,r8s,r10n,r11n,r12n}.txt', {eager: true, query: '?raw', import: 'default'})"
)
let authored: dict<string> = %raw(
  "import.meta.glob('/src/content/encounters/07-dt/raids/{r1n,r1s,r2s,r3s,r5s,r6s,r7s,r8s,r10n,r11n,r12n}/timeline.kdl', {eager: true, query: '?raw', import: 'default'})"
)

external plan: Source.document => TimelinePlan.timeline = "%identity"
@module("#src/engine/timeline/TimelineRuntime.res.js") @scope("timelineRuntime")
external create: Source.document => Runtime.frame = "create"
@module("#src/engine/timeline/TimelineRuntime.res.js") @scope("timelineRuntime")
external project: (Runtime.frame, TimelineUpcoming.options) => TimelineUpcoming.forecast = "project"
let advance = (frame, atMs, kind, fields) =>
  TimelineReplay.advance(frame, atMs, Some(kind), Some(fields))

let load = name => {
  let path = name ++ ".txt"
  let source = sources->Dict.get("/tests/fixtures/cactbot/" ++ path)->Option.getOrThrow
  let (rows, diagnostics) = Source.parseEvents(path, source)
  let kdl =
    authored
    ->Dict.get("/src/content/encounters/07-dt/raids/" ++ name ++ "/timeline.kdl")
    ->Option.getOrThrow
  {name, rows, diagnostics, document: Source.read(kdl)}
}
let initial = raid => create(raid.document)
let pull = raid =>
  advance(initial(raid), 0.0, "InCombat", dict{"inGameCombat": "1", "isGameEntering": "1"})
let first = raid => raid.document.phases->Array.get(0)->Option.getOrThrow
let phase = (raid, id) =>
  raid.document.phases
  ->Array.find(phase => phase.id == id)
  ->Option.getOrThrow(~message="Missing " ++ raid.name ++ " phase " ++ id)

let section = (id, start, stop) => {id, start, stop}
let within = (row: Source.sourceRow, window) => row.atMs >= window.start && row.atMs < window.stop

let sourceSync = (row, offset) =>
  Source.sourceSignals(row, -.offset)->Array.get(0)->Option.getOrThrow
let sourceEvent = (row: Source.sourceRow, offset): Source.comparedRow => {
  name: row.name,
  atMs: row.atMs +. offset,
  durationMs: row.durationMs,
  syncs: Source.sourceSignals(row, -.offset),
}
let authoredSync = (signal, offset) => {
  let compared = Source.authoredSignal(signal)
  {...compared, atMs: Some(compared.atMs->Option.getOr(0.0) +. offset)}
}
let authoredEvent = (event: TimelineScopes.event, offset): Source.comparedRow => {
  name: event.name,
  atMs: event.atMs +. offset,
  durationMs: event.durationMs,
  syncs: event.syncs->Array.map(sync => authoredSync(sync, offset)),
}
let eventDefinitions = raid => TimelinePlan.definitions(plan(raid.document))
let relocatedEvents = (raid, offset) =>
  eventDefinitions(raid)->Array.map(event => authoredEvent(event, offset(event)))
let inLoop = (event: TimelineScopes.event) => event.id->String.includes("/loop/")
let normalSync = (row: Source.sourceRow) => !row.visible && row.jump->Option.isNone
let visible = (row: Source.sourceRow) => row.visible
let wanted = (forecast: TimelineUpcoming.forecast, suffix) =>
  forecast.rows
  ->Array.find(row => row.eventId->String.endsWith(suffix))
  ->Option.map(row => row.remainingMs)
let identities = (forecast: TimelineUpcoming.forecast) =>
  forecast.rows->Array.map((row): projected => {eventId: row.eventId, remainingMs: row.remainingMs})
let last = (forecast: TimelineUpcoming.forecast) =>
  forecast.rows->Array.get(forecast.rows->Array.length - 1)->Option.map(row => row.remainingMs)

let r1n = load("r1n")
Vitest.verify("r1n preserves source rows, durations and syncs after rotating the loop seam", () => {
  r1n.diagnostics->Vitest.expect->Vitest.equal([])
  let rows = r1n.rows->Array.filter(row => row.visible && row.jump->Option.isNone)
  let expected = rows->Array.map(row => sourceEvent(row, 0.0))
  relocatedEvents(r1n, event => inLoop(event) ? 270200.0 : 0.0)
  ->Vitest.expect
  ->Vitest.equal(expected)
  let terminal = r1n.rows->Array.find(row => row.atMs == 492200.0)
  let opening = r1n.rows->Array.find(row => row.atMs == 272800.0)
  terminal
  ->Option.flatMap(row => row.signal)
  ->Vitest.expect
  ->Vitest.equal(opening->Option.flatMap(row => row.signal))
  terminal
  ->Option.flatMap(row => row.jump)
  ->Vitest.expect
  ->Vitest.equal({"kind": "forcejump", "target": "loop"})
})
Vitest.verify("r1n preserves hidden synchronization rows independently of display rows", () => {
  let actual = r1n.document.phases->Array.flatMap(phase =>
    phase.syncs
    ->Array.map(sync => authoredSync(sync.signal, 0.0))
    ->Array.concat(
      phase.loops->Array.flatMap(
        loop => loop.loopSyncs->Array.map(sync => authoredSync(sync.signal, 270200.0)),
      ),
    )
  )
  let expected = r1n.rows->Array.filter(normalSync)->Array.map(row => sourceSync(row, 0.0))
  actual->Vitest.expect->Vitest.equal(expected)
})

let r1s = load("r1s")
[
  section("fight/opening", 0.0, 318600.0),
  section("fight/cleaves-first", 318600.0, 369700.0),
  section("fight/baits-first", 400000.0, 458000.0),
  section("fight/second-mouser", 500000.0, Float.Constants.positiveInfinity),
]->Array.forEach(window =>
  Vitest.verify("r1s preserves rows, durations and sync windows in " ++ window.id, () => {
    r1s.diagnostics->Vitest.expect->Vitest.equal([])
    let phase = phase(r1s, window.id)
    let rows = r1s.rows->Array.filter(row => within(row, window) && row.jump->Option.isNone)
    phase.events
    ->Array.map(event => authoredEvent(event, window.start))
    ->Vitest.expect
    ->Vitest.equal(rows->Array.filter(visible)->Array.map(row => sourceEvent(row, 0.0)))
    // Section-opening evidence belongs to step entry rather than resynchronization.
    phase.syncs
    ->Array.map(sync => authoredSync(sync.signal, window.start))
    ->Vitest.expect
    ->Vitest.equal(
      rows
      ->Array.filter(row => !row.visible && row.atMs != window.start)
      ->Array.map(row => sourceSync(row, 0.0)),
    )
  })
)
Vitest.verify("r1s merges both Bloody Scratch jumps into one second-Mouser event", () => {
  let destination = r1s.rows->Array.find(row => row.atMs == 500000.0)
  destination->Option.map(row => row.name)->Vitest.expect->Vitest.equal("Bloody Scratch")
  [369700.0, 458000.0]->Array.forEach(atMs => {
    let terminal = r1s.rows->Array.find(row => row.atMs == atMs)
    terminal
    ->Option.flatMap(row => row.jump)
    ->Vitest.expect
    ->Vitest.equal({"kind": "forcejump", "target": "tiles2"})
    terminal
    ->Option.flatMap(row => row.signal)
    ->Vitest.expect
    ->Vitest.equal(destination->Option.flatMap(row => row.signal))
  })
})

let r2s = load("r2s")
let r3s = load("r3s")
let r5s = load("r5s")
let r6s = load("r6s")
let r7s = load("r7s")
[r2s, r3s, r5s, r6s, r7s]->Array.forEach(raid =>
  Vitest.verify(
    raid.name ++ " preserves source events, durations and synchronization windows",
    () => {
      raid.diagnostics->Vitest.expect->Vitest.equal([])
      let expected = raid.rows->Array.filter(visible)->Array.map(row => sourceEvent(row, 0.0))
      eventDefinitions(raid)
      ->Array.map(event => authoredEvent(event, 0.0))
      ->Vitest.expect
      ->Vitest.equal(expected)
      first(raid).syncs
      ->Array.map(sync => Source.authoredSignal(sync.signal))
      ->Vitest.expect
      ->Vitest.equal(
        raid.rows
        ->Array.filter(row => normalSync(row) && row.signal->Option.isSome)
        ->Array.map(row => sourceSync(row, 0.0)),
      )
    },
  )
)

let recover = (raid, atMs, id, source) =>
  advance(initial(raid), atMs, "Ability", dict{"id": id, "source": source})
let hasOrigin = (frame: Runtime.frame, origin) =>
  frame.clocks->Array.some(clock => clock.originMs == origin)
let noPastRows = (forecast: TimelineUpcoming.forecast) =>
  forecast.rows->Array.every(row => row.remainingMs >= 0.0)
[
  ("9C25", 247600.0, "/honey-b-live-2nd-beat-2539"),
  ("9C26", 406500.0, "/honey-b-live-3rd-beat-4128"),
]->Array.forEach(((id, resumeAt, next)) =>
  Vitest.verify("r2s recovers at " ++ id ++ " without the earlier cast-start signal", () => {
    let frame = recover(r2s, 10000.0, id, "Honey B. Lovely")
    hasOrigin(frame, 10000.0 -. resumeAt)->Vitest.expect->Vitest.equal(true)
    let projected = project(frame, {horizonMs: 30000.0, maxRows: 100.0})
    wanted(projected, next)->Vitest.expect->Vitest.equal(6300.0)
    noPastRows(projected)->Vitest.expect->Vitest.equal(true)
  })
)
[("9407", 109300.0), ("9427", 370800.0)]->Array.forEach(((id, resumeAt)) =>
  Vitest.verify("r3s recovers at Doping " ++ id ++ " without replaying past rows", () => {
    let fields = dict{"id": id, "source": "Brute Bomber"}
    let frame = recover(r3s, 10000.0, id, "Brute Bomber")
    hasOrigin(frame, 10000.0 -. resumeAt)->Vitest.expect->Vitest.equal(true)
    let projected = project(frame, {horizonMs: 700000.0, maxRows: 200.0})
    noPastRows(projected)->Vitest.expect->Vitest.equal(true)
    last(projected)->Vitest.expect->Vitest.equal(675200.0 -. resumeAt)
    let duplicate = advance(frame, 10001.0, "Ability", fields)
    duplicate.serial->Vitest.expect->Vitest.equal(frame.serial)
  })
)
["9425", "9423", "93E7", "93FB", "93F4"]->Array.forEach(id =>
  Vitest.verify("r3s does not cold-start on recurring " ++ id, () =>
    recover(r3s, 10000.0, id, "Brute Bomber").running->Vitest.expect->Vitest.equal(false)
  )
)
[(r2s, 620000.0, 608100.0), (r3s, 700000.0, 675200.0)]->Array.forEach(((raid, horizonMs, final)) =>
  Vitest.verify(raid.name ++ " forecasts the final attack without further observations", () => {
    let projected = project(pull(raid), {horizonMs, maxRows: 200.0})
    projected.truncated->Vitest.expect->Vitest.equal(false)
    last(projected)->Vitest.expect->Vitest.equal(final)
  })
)
let recoveryCases = (raid, source, cases) =>
  cases->Array.forEach(((id, atMs, suffix, delay)) =>
    Vitest.verify(
      raid.name ++ " recovers at " ++ id ++ " with the same forecast as a full pull",
      () => {
        let fields = dict{"id": id, "source": source}
        let options = {TimelineUpcoming.horizonMs: 240000.0, maxRows: 200.0}
        let active = pull(raid)
        let normal = advance(active, atMs, "Ability", fields)
        normal.serial->Vitest.expect->Vitest.equal(active.serial)
        normal.timelineError->Vitest.expect->Vitest.equal(None)
        let full = project(normal, options)
        wanted(full, suffix)->Vitest.expect->Vitest.equal(delay)
        let recovered = project(advance(initial(raid), atMs, "Ability", fields), options)
        identities(recovered)->Vitest.expect->Vitest.equal(identities(full))
        wanted(recovered, suffix)->Vitest.expect->Vitest.equal(delay)
      },
    )
  )
recoveryCases(
  r2s,
  "Honey B. Lovely",
  [
    ("9C25", 247600.0, "honey-b-live-2nd-beat-2539", 6300.0),
    ("9C26", 406500.0, "honey-b-live-3rd-beat-4128", 6300.0),
  ],
)
recoveryCases(
  r3s,
  "Brute Bomber",
  [
    ("9407", 109300.0, "middle-1340", 24700.0),
    ("9427", 370800.0, "octoboom-bombarian-special-quadroboom-bombarian-special-3899", 19100.0),
  ],
)
recoveryCases(
  r5s,
  "Dancing Green",
  [
    ("A370", 382300.0, "get-down-out-protean-1-3826", 300.0),
    ("A770", 428200.0, "middle-4424", 14200.0),
  ],
)
recoveryCases(
  r6s,
  "Sugar Riot",
  [("A668", 91300.0, "layer-1075", 16200.0), ("A663", 428300.0, "double-style-4484", 20100.0)],
)
recoveryCases(
  r7s,
  "Brute Abombinator",
  [
    ("A57C", 148000.0, "grappling-ivy-1586", 10600.0),
    ("A59E", 352100.0, "stoneringer-2-stoneringers-3953", 43200.0),
    ("A5B0", 476500.0, "spore-sac-cast-4816", 5100.0),
    ("A90A", 579600.0, "strange-seeds-seeds-drop-5857", 6100.0),
  ],
)

let r8s = load("r8s")
Vitest.verify(
  "r8s preserves the source display rows and sync windows across the platforms transition",
  () => {
    r8s.diagnostics->Vitest.expect->Vitest.equal([])
    let expected =
      r8s.rows
      ->Array.filter(row => row.visible && row.atMs != 605000.0)
      ->Array.map(row => sourceEvent(row, 0.0))
    relocatedEvents(r8s, event => event.id->String.startsWith("fight/platforms/") ? 606000.0 : 0.0)
    ->Vitest.expect
    ->Vitest.equal(expected)
  },
)
Vitest.verify("r8s preserves hidden syncs except the A82D phase transition", () => {
  let actual =
    r8s.document.phases->Array.flatMap(phase =>
      phase.syncs->Array.map(
        sync => authoredSync(sync.signal, phase.id == "fight/platforms" ? 606000.0 : 0.0),
      )
    )
  let expected =
    r8s.rows
    ->Array.filter(row => normalSync(row) && row.signal->Option.isSome && row.atMs != 606000.0)
    ->Array.map(row => sourceSync(row, 0.0))
  actual->Vitest.expect->Vitest.equal(expected)
})
Vitest.verify(
  "r8s starts the platforms clock at the observed A82D during a pull or recovery",
  () => {
    let fields = dict{"id": "A82D", "source": "Howling Blade"}
    let full = advance(pull(r8s), 498000.0, "Ability", fields)
    let recovered = advance(initial(r8s), 498000.0, "Ability", fields)
    let options = {TimelineUpcoming.horizonMs: 80000.0, maxRows: 100.0}
    full.phaseId->Vitest.expect->Vitest.equal("fight/platforms")
    let projection = project(full, options)
    identities(projection)->Vitest.expect->Vitest.equal(project(recovered, options)->identities)
    wanted(projection, "quake-iii-6623")->Vitest.expect->Vitest.equal(56300.0)
  },
)
Vitest.verify(
  "r8s recovers the post-adds schedule from the map signal before Ravenous Saber",
  () => {
    let fields = dict{"flags": "00080004", "location": "01"}
    let options = {TimelineUpcoming.horizonMs: 20000.0, maxRows: 20.0}
    let full = project(advance(pull(r8s), 300000.0, "MapEffect", fields), options)
    let recovered = project(advance(initial(r8s), 300000.0, "MapEffect", fields), options)
    identities(recovered)->Vitest.expect->Vitest.equal(identities(full))
    wanted(recovered, "ravenous-saber-1-3568")->Vitest.expect->Vitest.equal(13000.0)
  },
)

let r10n = load("r10n")
Vitest.verify("r10n preserves every visible source row, duration and active sync", () => {
  r10n.diagnostics->Vitest.expect->Vitest.equal([])
  let expected =
    r10n.rows
    ->Array.filter(visible)
    ->Array.map(row => {
      let event = sourceEvent(row, 0.0)
      // The finale uses the spelling from the opening schedule.
      {...event, name: event.name->String.replace("Alley-Oop ", "Alley-oop ")}
    })
  relocatedEvents(r10n, event => inLoop(event) ? 424200.0 : 0.0)
  ->Vitest.expect
  ->Vitest.equal(expected)
})
Vitest.verify(
  "r10n retains hidden syncs and repeats the closing cast at its source-relative time",
  () => {
    let actual =
      r10n.document.phases->Array.flatMap(phase =>
        phase.syncs->Array.map(sync => Source.authoredSignal(sync.signal))
      )
    actual
    ->Vitest.expect
    ->Vitest.equal(r10n.rows->Array.filter(normalSync)->Array.map(row => sourceSync(row, 0.0)))
    let terminal = r10n.rows->Array.find(row => row.atMs == 579300.0)
    terminal
    ->Option.flatMap(row => row.jump)
    ->Vitest.expect
    ->Vitest.equal({"kind": "forcejump", "target": "loop"})
    let repeat = first(r10n).loops->Array.get(0)
    repeat->Vitest.expect->Vitest.matches(({startMs: 424200.0, everyMs: 152500.0}: loopWindow))
    repeat
    ->Option.map(loop => loop.loopSyncs->Array.map(sync => authoredSync(sync.signal, 576700.0)))
    ->Vitest.expect
    ->Vitest.equal([terminal->Option.map(row => sourceSync(row, 0.0))])
  },
)

let r11n = load("r11n")
let repeatedOpening = r11n.rows->Array.filter(row => row.atMs > 427500.0 && row.atMs < 451400.0)
Vitest.verify(
  "r11n preserves source rows, durations and syncs across the rotated loop seam",
  () => {
    r11n.diagnostics->Vitest.expect->Vitest.equal([])
    let expected =
      r11n.rows
      ->Array.filter(visible)
      ->Array.map(row => sourceEvent(row, 0.0))
      ->Array.concat(
        repeatedOpening->Array.filter(visible)->Array.map(row => sourceEvent(row, 134300.0)),
      )
    relocatedEvents(r11n, event => inLoop(event) ? 451400.0 : 0.0)
    ->Vitest.expect
    ->Vitest.equal(expected)
    r11n.rows
    ->Array.find(row => row.atMs == 561800.0)
    ->Option.flatMap(row => row.jump)
    ->Vitest.expect
    ->Vitest.equal({"kind": "forcejump", "target": "r11n-loop"})
    first(r11n).loops
    ->Array.get(0)
    ->Vitest.expect
    ->Vitest.matches(({startMs: 451400.0, everyMs: 134300.0}: loopWindow))
  },
)
Vitest.verify("r11n retains hidden source syncs and the repeated Kick set", () => {
  let actual = r11n.document.phases->Array.flatMap(phase =>
    phase.syncs
    ->Array.map(sync => authoredSync(sync.signal, 0.0))
    ->Array.concat(
      phase.loops->Array.flatMap(
        loop => loop.loopSyncs->Array.map(sync => authoredSync(sync.signal, 451400.0)),
      ),
    )
  )
  let expected =
    r11n.rows
    ->Array.filter(normalSync)
    ->Array.map(row => sourceSync(row, 0.0))
    ->Array.concat(
      repeatedOpening
      ->Array.filter(row => !row.visible)
      ->Array.map(row => sourceSync(row, 134300.0)),
    )
  actual->Vitest.expect->Vitest.equal(expected)
})

let r12n = load("r12n")
[
  section("p1/opening", 0.0, 349000.0),
  section("p1/repeat", 158600.0, 349000.0),
  section("p1/enrage", 500000.0, 563300.0),
  section("p2/main", 1000000.0, 1061000.0),
]->Array.forEach(window =>
  Vitest.verify("r12n preserves source rows, durations and sync windows in " ++ window.id, () => {
    r12n.diagnostics->Vitest.expect->Vitest.equal([])
    let phase = phase(r12n, window.id)
    let actual =
      phase.events
      ->Array.map(event => authoredEvent(event, window.start))
      ->Array.concat(
        phase.loops->Array.flatMap(
          loop =>
            loop.loopEvents->Array.map(event => authoredEvent(event, window.start +. loop.startMs)),
        ),
      )
    let rows = r12n.rows->Array.filter(row => within(row, window))
    actual
    ->Vitest.expect
    ->Vitest.equal(rows->Array.filter(visible)->Array.map(row => sourceEvent(row, 0.0)))
    phase.syncs
    ->Array.map(sync => authoredSync(sync.signal, window.start))
    ->Vitest.expect
    ->Vitest.equal(
      rows
      ->Array.filter(
        row =>
          normalSync(row) &&
          row.signal->Option.mapOr(true, signal => signal.kind != "ActorControl"),
      )
      ->Array.map(row => sourceSync(row, 0.0)),
    )
  })
)
