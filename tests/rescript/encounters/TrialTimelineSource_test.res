module Source = TimelineSourceParity
type trial = {
  name: string,
  rows: array<Source.sourceRow>,
  diagnostics: array<unknown>,
  document: Source.document,
}
type clock = {
  id: string,
  start: float,
  stop: float,
  loopIndex?: int,
}
type loopWindow = {startMs: float, everyMs: float}

let authored: dict<string> = %raw(
  "import.meta.glob('/src/content/encounters/07-dt/trials/*/timeline.kdl', {eager: true, query: '?raw', import: 'default'})"
)
let upstream: dict<string> = %raw(
  "import.meta.glob('/tests/fixtures/cactbot/{doomtrain,doomtrain-ex,enuo,enuo-ex,necron-ex,queen-eternal,queen-eternal-ex,shinryu-un,tsukuyomi-un,valigarmanda,valigarmanda-ex,zelenia-ex,zoraal-ja,zoraal-ja-ex,sephirot-un}.txt', {eager: true, query: '?raw', import: 'default'})"
)
@module("#src/content/encounters/06-ew/trials/sephirot-un/timeline.kdl?raw")
external sephirot: string = "default"
external plan: Source.document => TimelinePlan.timeline = "%identity"

let load = name => {
  let path = name ++ ".txt"
  let source = upstream->Dict.get("/tests/fixtures/cactbot/" ++ path)->Option.getOrThrow
  let (rows, diagnostics) = Source.parseEvents(path, source)
  let kdl =
    authored
    ->Dict.get("/src/content/encounters/07-dt/trials/" ++ name ++ "/timeline.kdl")
    ->Option.getOrThrow
  {name, rows, diagnostics, document: Source.read(kdl)}
}

let phase = (trial, id) =>
  trial.document.phases
  ->Array.find(phase => phase.id == id)
  ->Option.getOrThrow(~message="Missing " ++ trial.name ++ " step " ++ id)

let body = (trial, clock) =>
  switch clock.loopIndex {
  | None => Source.phaseBody(phase(trial, clock.id))
  | Some(index) =>
    phase(trial, clock.id).loops->Array.get(index)->Option.getOrThrow->Source.loopBody
  }

let visible = (trial: trial) => trial.rows->Array.filter(row => row.visible)
let definitions = trial => TimelinePlan.definitions(plan(trial.document))
let requireParsed = trial => Vitest.expect(trial.diagnostics)->Vitest.equal([])
let counts = (trial, source, authored) => {
  requireParsed(trial)
  Vitest.expect(visible(trial)->Array.length)->Vitest.equal(source)
  Vitest.expect(
    definitions(trial)->Array.filter(event => event.visible)->Array.length,
  )->Vitest.equal(authored)
}

let normalizeIds = (source: Source.sourceSignal) => {
  let fields =
    source.fields
    ->Dict.toArray
    ->Array.map(((key, values)) => {
      let alternatives =
        key == "id" ? values->Array.flatMap(value => value->String.split("|")) : values
      (key, alternatives)
    })
    ->Dict.fromArray
  {...source, fields}
}

let expected = (
  rows: array<Source.sourceRow>,
  ~convertedTimes=[],
  ~convertedKinds=[],
  ~hiddenTimes=[],
  ~hiddenKinds=[],
  ~splitIds=false,
) =>
  rows->Array.map(row => {
    let converted =
      convertedTimes->Array.includes(row.atMs) ||
        row.signal->Option.mapOr(false, signal => convertedKinds->Array.includes(signal.kind))
    let hidden =
      !row.visible &&
      (hiddenTimes->Array.includes(row.atMs) ||
        row.signal->Option.mapOr(false, signal => hiddenKinds->Array.includes(signal.kind)))
    if converted || hidden {
      {...row, signal: None}
    } else if splitIds {
      {...row, signal: row.signal->Option.map(normalizeIds)}
    } else {
      row
    }
  })

let byClock = (trial, rows: array<Source.sourceRow>, clocks: array<clock>) => {
  clocks->Array.forEach(({id, start, stop} as clock) => {
    let owner = switch clock.loopIndex {
    | None => id
    | Some(index) => id ++ " loop " ++ Int.toString(index + 1)
    }
    Vitest.verify(trial.name ++ " preserves the local rows and sync windows for " ++ owner, () => {
      requireParsed(trial)
      let selected = rows->Array.filter(row => row.Source.atMs >= start && row.atMs < stop)
      Source.scheduleMatches(selected, body(trial, clock), start)
    })
  })
}

let clock = (id, start, stop) => {id, start, stop}
let loop = (id, start, stop) => {id, start, stop, loopIndex: 0}
let unbounded = Float.Constants.positiveInfinity

let doomtrain = load("doomtrain")
byClock(
  doomtrain,
  expected(
    doomtrain.rows,
    ~convertedKinds=["NameToggle", "ActorControl"],
    ~convertedTimes=[500000.0],
  ),
  [
    clock("train/opening", 0.0, 500000.0),
    clock("train/car-four", 500000.0, 596800.0),
    clock("train/car-five", 603500.0, 709400.0),
    clock("train/add-enrage", 2000000.0, unbounded),
  ],
)
let doomtrainEx = load("doomtrain-ex")
byClock(
  doomtrainEx,
  expected(
    doomtrainEx.rows,
    ~convertedKinds=["NameToggle", "ActorControl"],
    ~convertedTimes=[500000.0],
  ),
  [
    clock("train/opening", 0.0, 500000.0),
    clock("train/restored", 500000.0, 1000000.0),
    clock("train/add-enrage", 2000000.0, unbounded),
  ],
)

let enuo = load("enuo")
byClock(
  enuo,
  expected(enuo.rows, ~convertedKinds=["MapEffect", "ActorControl"], ~convertedTimes=[494600.0]),
  [
    clock("fight/opening", 0.0, 185200.0),
    clock("fight/add-lines", 185200.0, 200200.0),
    clock("fight/beacon", 299600.0, 306000.0),
    clock("fight/beacon-lines", 306000.0, 321000.0),
    clock("fight/portal", 441200.0, 494600.0),
    clock("fight/second-opening", 494600.0, 575300.0),
    clock("fight/second-repeat", 575300.0, 784500.0),
  ],
)
let enuoEx = load("enuo-ex")
byClock(
  enuoEx,
  expected(enuoEx.rows, ~convertedKinds=["MapEffect", "ActorControl"]),
  [
    clock("fight/opening", 0.0, 300000.0),
    clock("fight/beacon", 300000.0, 302500.0),
    clock("fight/beacon-repeat", 302500.0, 317500.0),
    clock("fight/portal", 486200.0, 507900.0),
    clock("fight/second", 507900.0, unbounded),
  ],
)

let necron = load("necron-ex")
byClock(
  necron,
  expected(
    necron.rows,
    ~convertedKinds=["ActorControl", "AddedCombatant"],
    ~convertedTimes=[1000000.0],
    ~splitIds=true,
  ),
  [
    clock("fight/opening", 0.0, 400000.0),
    clock("fight/solo-dps", 400000.0, 600000.0),
    clock("fight/solo-healer", 600000.0, 800000.0),
    clock("fight/solo-tank", 800000.0, 1000000.0),
    clock("fight/specters", 1000000.0, unbounded),
  ],
)

let zelenia = load("zelenia-ex")
Vitest.verify("zelenia-ex preserves the fixed schedule, reset signal and sync windows", () => {
  requireParsed(zelenia)
  Vitest.expect(
    definitions(zelenia)->Array.filter(event => event.visible)->Array.length,
  )->Vitest.equal(123)
  let reset =
    zelenia.rows->Array.find(row => row.name == "--Reset--")->Option.flatMap(row => row.signal)
  Vitest.expect(reset)->Vitest.matches({
    "kind": "ActorControl",
    "fields": {"command": ["4000000F"]},
  })
  Source.scheduleMatches(
    expected(zelenia.rows, ~hiddenKinds=["ActorControl"], ~splitIds=true),
    Source.phaseBody(phase(zelenia, "fight/main")),
    0.0,
  )
})
let zoraalJaEx = load("zoraal-ja-ex")
Vitest.verify("zoraal-ja-ex preserves the fixed schedule and sync windows", () => {
  requireParsed(zoraalJaEx)
  Vitest.expect(
    definitions(zoraalJaEx)->Array.filter(event => event.visible)->Array.length,
  )->Vitest.equal(90)
  Source.scheduleMatches(
    expected(zoraalJaEx.rows, ~splitIds=true),
    Source.phaseBody(phase(zoraalJaEx, "fight/main")),
    0.0,
  )
})

let valigarmanda = load("valigarmanda")
// Transition controls account for these source syncs at new clock origins.
byClock(
  valigarmanda,
  expected(
    valigarmanda.rows,
    ~convertedTimes=[108400.0, 1800000.0, 1872500.0, 2108700.0, 2607200.0],
  ),
  [
    clock("opening/main", 0.0, 200000.0),
    clock("opening/storm-ice", 508400.0, 800000.0),
    clock("opening/ice-storm", 1008400.0, 1300000.0),
    clock("intermission/beacons", 1595800.0, 1609900.0),
    clock("intermission/aftermath", 1800000.0, 1900000.0),
    clock("reprise/storm-first", 2000000.0, 2108700.0),
    clock("reprise/ice-second", 2108700.0, 2252400.0),
    clock("reprise/ice-first", 2500000.0, 2607200.0),
    clock("reprise/storm-second", 2607200.0, 2752200.0),
  ],
)
let valigarmandaEx = load("valigarmanda-ex")
byClock(
  valigarmandaEx,
  expected(
    valigarmandaEx.rows,
    ~convertedTimes=[1000000.0, 2000000.0, 3000000.0, 4000000.0],
    ~splitIds=true,
  ),
  [
    clock("opening/fire", 0.0, 195000.0),
    clock("intermission/beacons", 195000.0, 204200.0),
    clock("intermission/tulidisaster", 1000000.0, 1100000.0),
    clock("elements/storm", 2000000.0, 2200000.0),
    clock("elements/ice", 3000000.0, 3200000.0),
    clock("finale/wrath", 4000000.0, 4100000.0),
  ],
)

let verifyCry = (trial, sourceCount, authoredCount, origin, first, last, hits, ~splitIds=false) =>
  Vitest.verify(
    trial.name ++ " accounts for six source Cry hits represented by one repeating row",
    () => {
      counts(trial, sourceCount, authoredCount)
      let sourceRows = trial.rows->Array.filter(row => row.atMs >= first && row.atMs <= last)
      let repeat = phase(trial, "intermission/beacons").loops->Array.get(0)
      Vitest.expect(sourceRows->Array.map(row => row.atMs -. origin))->Vitest.equal(hits)
      Vitest.expect(repeat)->Vitest.matches(
        ({startMs: first -. origin, everyMs: 6000.0}: loopWindow),
      )
      let actual =
        repeat
        ->Option.flatMap(loop => Source.loopBody(loop).events->Array.get(0))
        ->Option.map(event => event.syncs->Array.map(Source.authoredSignal))
      let expected =
        expected(sourceRows->Array.slice(~start=0, ~end=1), ~splitIds)->Array.flatMap(row =>
          Source.sourceSignals(row, first)
        )
      Vitest.expect(actual)->Vitest.equal(expected)
    },
  )

verifyCry(
  valigarmanda,
  107,
  102,
  1595800.0,
  1609900.0,
  1639900.0,
  [14100.0, 20100.0, 26100.0, 32100.0, 38100.0, 44100.0],
)
verifyCry(
  valigarmandaEx,
  86,
  81,
  195000.0,
  204200.0,
  234200.0,
  [9200.0, 15200.0, 21200.0, 27200.0, 33200.0, 39200.0],
  ~splitIds=true,
)

let shinryu = load("shinryu-un")
byClock(
  shinryu,
  expected(shinryu.rows, ~convertedTimes=[500000.0, 800000.0, 1046000.0]),
  [
    clock("fight/elements", 0.0, 500000.0),
    clock("fight/adds", 500000.0, 800000.0),
    clock("fight/tail", 800000.0, 1046000.0),
    clock("fight/wings", 1046000.0, 1200000.0),
  ],
)
Vitest.verify("shinryu-un covers every visible row in the pinned source", () =>
  counts(shinryu, 83, 83)
)

let tsukuyomi = load("tsukuyomi-un")
byClock(
  tsukuyomi,
  expected(
    tsukuyomi.rows,
    ~convertedTimes=[200000.0, 500000.0, 800000.0, 1000000.0, 1114100.0, 1362200.0],
    ~hiddenTimes=[1588400.0],
  ),
  [
    clock("opening/main", 0.0, 21900.0),
    clock("opening/main/nightfall/lead-first", 200000.0, 300000.0),
    clock("opening/main/nightfall/steel-first", 500000.0, 600000.0),
    clock("adds/waves", 800000.0, 1000000.0),
    clock("adds/zenos", 1000000.0, 1100000.0),
    clock("moon/crescent", 1114100.0, 1362200.0),
    clock("final/rotation", 1362200.0, 1588400.0),
    clock("final/enrage", 1588400.0, 1595400.0),
    clock("final/lunacy-loop", 1595400.0, 1605400.0),
  ],
)

let forcedJump = (row: Source.sourceRow) =>
  row.jump->Option.mapOr(false, jump => jump.kind == "forcejump")
Vitest.verify("tsukuyomi-un accounts for the previews and shared Lunacy boundary", () => {
  requireParsed(tsukuyomi)
  let visible = visible(tsukuyomi)
  let previews = visible->Array.filter(row => row.atMs >= 21900.0 && row.atMs < 200000.0)
  let boundary = visible->Array.filter(forcedJump)
  Vitest.expect(previews->Array.length)->Vitest.equal(5)
  Vitest.expect(boundary)->Vitest.matches([
    {"atMs": 1605400.0, "name": "Lunacy", "beforeMs": 500.0, "afterMs": 500.0},
  ])
  Vitest.expect(definitions(tsukuyomi)->Array.length)->Vitest.equal(
    visible->Array.length - previews->Array.length - boundary->Array.length,
  )
})

let queen = load("queen-eternal")
byClock(
  queen,
  expected(queen.rows, ~convertedTimes=[241000.0, 400000.0, 581300.0, 900000.0, 931800.0]),
  [
    clock("queen/opening", 0.0, 248100.0),
    loop("queen/opening", 248100.0, 308600.0),
    clock("queen/castellation", 400000.0, 581300.0),
    clock("queen/first-authority", 581300.0, 691900.0),
    loop("queen/authority-hold", 691900.0, 802000.0),
    clock("queen/second-authority", 900000.0, 931800.0),
    clock("queen/finale", 931800.0, 1068600.0),
    loop("queen/finale", 1068600.0, 1134400.0),
  ],
)
let queenEx = load("queen-eternal-ex")
byClock(
  queenEx,
  expected(queenEx.rows, ~convertedTimes=[1000000.0], ~splitIds=true),
  [clock("queen/elemental", 0.0, 1000000.0), clock("queen/preservation", 1000000.0, 1250000.0)],
)
Vitest.verify("queen-eternal-ex preserves all 93 visible rows across the enrage transition", () =>
  counts(queenEx, 93, 93)
)

let zoraalJa = load("zoraal-ja")
byClock(
  zoraalJa,
  expected(zoraalJa.rows, ~convertedTimes=[293000.0, 391300.0]),
  [
    clock("fight/duel", 0.0, 144500.0),
    loop("fight/duel", 144500.0, 180400.0),
    clock("fight/intermission", 293000.0, 391300.0),
    clock("fight/platforms", 391300.0, 602300.0),
    loop("fight/platforms", 602300.0, 789700.0),
  ],
)
let repeatWindows = (trial, sourceCount, authoredCount, jumps, windows) => {
  counts(trial, sourceCount, authoredCount)
  Vitest.expect(trial.rows->Array.filter(forcedJump)->Array.map(row => row.atMs))->Vitest.equal(
    jumps,
  )
  Vitest.expect(
    trial.document.phases
    ->Array.flatMap(phase => phase.loops)
    ->Array.map(loop => (loop.startMs, loop.everyMs)),
  )->Vitest.equal(windows)
}
Vitest.verify("queen-eternal accounts for the three hold or repeat boundaries", () =>
  repeatWindows(
    queen,
    114,
    112,
    [308600.0, 802000.0, 1134400.0],
    [(248100.0, 60500.0), (0.0, 110100.0), (136800.0, 65800.0)],
  )
)
Vitest.verify("zoraal-ja represents both jumps with repeat openings", () =>
  repeatWindows(zoraalJa, 79, 77, [180400.0, 789700.0], [(144500.0, 35900.0), (211000.0, 187400.0)])
)

Vitest.verify("sephirot-un preserves the source schedules on the opening and final clocks", () => {
  let source = upstream->Dict.get("/tests/fixtures/cactbot/sephirot-un.txt")->Option.getOrThrow
  let (rows, diagnostics) = Source.parseEvents("sephirot-un", source)
  let trial = {name: "sephirot-un", rows, diagnostics, document: Source.read(sephirot)}
  requireParsed(trial)
  let rows = rows->Array.filter(row => !Source.jumpsToStart(row))
  let opening =
    rows
    ->Array.filter(row => row.atMs < 500000.0)
    ->Array.map(row => row.jump->Option.isSome ? {...row, signal: None} : row)
  let final = expected(
    rows->Array.filter(row => row.atMs >= 1000000.0),
    ~convertedTimes=[1000000.0],
  )
  Source.scheduleMatches(opening, Source.phaseBody(phase(trial, "opening/sephirot")), 0.0)
  Source.scheduleMatches(final, Source.phaseBody(phase(trial, "final/sephirot")), 1000000.0)
})
