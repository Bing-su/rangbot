module Router = EncounterRouter
module Query = PositionQueryFields

type url
type args = {positionals: array<string>}
type step = {at: float, input: RoutedSession.state => unknown}
type scenario = {
  name: string,
  registration: EncounterCompiler.registration,
  steps: array<step>,
  cycleMs: float,
  cycles: int,
  alertsPerCycle: int,
}
type context = {query: option<Query.outcome>}
type count = {count: int}
type logKind = | @as("gameLog") GameLog
type logMatch = {code: string, text: string}
type alert = {messageKey: string}
type queryRule = {
  id: string,
  eventKind: logKind,
  match: logMatch,
  request: context => Query.request,
  alert: alert,
  resolve: context => count,
}
type log = {kind: string, imported: bool, line: string}
type control = {kind: string}
type reply = {kind: string, requestId: string, result: PositionQuery.reply}
type ordered = {elapsedMs: float, sequence: int, sourceId: string}
type latencies
type memory = {heapUsed: float, rss: float}
type cpu = {user: float, system: float}
type counters = {
  mutable records: int,
  mutable alerts: int,
  mutable peakPendingAlerts: int,
  mutable peakRuleTasks: int,
  mutable peakPositionRequests: int,
}
type measurement = {
  scenario: string,
  runtime: string,
  input: string,
  ...counters,
  wallMs: int,
  cpuMs: int,
  recordsPerSecond: int,
  stepP50Us: int,
  stepP95Us: int,
  stepMaxUs: int,
  heapDeltaBytes: float,
  rssDeltaBytes: float,
  gcAvailable: bool,
  capturedRecordsPerCycle: int,
}

@module("node:util") external parseArgs: {"allowPositionals": bool} => args = "parseArgs"
@module("node:assert") external require: (bool, string) => unit = "ok"
@module("node:assert") external same: ('value, 'value, string) => unit = "strictEqual"
@new external url: (string, string) => url = "URL"
@module("node:fs") external read: ('path, @as("utf8") _) => string = "readFileSync"
@module("node:process") external memoryUsage: unit => memory = "memoryUsage"
@module("node:process") external cpuUsage: (~before: cpu=?) => cpu = "cpuUsage"
@val @scope("performance") external now: unit => float = "now"
@val @scope("process") external nodeVersion: string = "version"
@val @scope(("process", "versions")) external bunVersion: option<string> = "bun"
@val @scope("globalThis") external gc: option<unit => unit> = "gc"
@val @scope(("process", "stdout")) external stdout: string => unit = "write"
@val @scope("JSON") external json: 'data => string = "stringify"
@new external latencies: int => latencies = "Float64Array"
@set_index external sample: (latencies, int, float) => unit = ""
@send external sort: latencies => unit = "sort"
@send external at: (latencies, int) => option<float> = "at"
@get external size: latencies => int = "length"
@val @scope("Object") external order: (dict<unknown>, unknown, ordered) => unknown = "assign"
@val external moduleUrl: string = "import.meta.url"
@val external main: bool = "import.meta.main"
external prepare: EncounterCompiler.factory => ContentCompiler.compiled => EncounterCompiler.registration =
  "%identity"
external trigger: queryRule => EncounterDefinition.trigger = "%identity"
external raw: 'value => unknown = "%identity"
external timelineFrame: SessionTimelineCues.frame => TimelineState.frame = "%identity"

let sourceId = "measure-ordered-session"
let logLine = (at, line): step => {at, input: _ => raw(({kind: "log", imported: false, line}: log))}
let log = (at, text) => logLine(at, "[12:00:00.000] " ++ text)
let echo = (at, text) => log(at, "ChatLog 00:0038::" ++ text)
let control = (at, kind): step => {at, input: _ => raw(({kind: kind}: control))}
let assets = directory => {
  let read = file => read(url("../src/content/encounters/" ++ directory ++ "/" ++ file, moduleUrl))
  ContentCompiler.compileContent(
    ContentCatalog.readCatalogs({en: read("en.toml"), ko: read("ko.toml")}),
    GlobalCatalogs.readGlobalCatalogs(),
    Some(read("timeline.kdl")),
  )
}

let replyFrom = (state: RoutedSession.state, actorIds) => {
  let session = state.session
  let request = switch session.positionRequests->Array.get(0) {
  | Some(request) => request
  | None => JsError.throwWithMessage("The previous input must issue a real owned query")
  }
  let positions = actorIds->Array.mapWithIndex((actorId, index): Query.sample => {
    actorId,
    sampledAtMs: session.elapsedMs +. 1.0,
    x: Int.toFloat(mod(index, 32)),
    y: Int.toFloat(index / 32),
    health: {current: 50.0, maximum: 100.0},
  })
  raw(
    (
      {
        kind: "positionQueryResult",
        requestId: request.requestId,
        result: Positions({positions: positions}),
      }: reply
    ),
  )
}

let queryScenario = count => {
  let actorIds = Array.fromInitializer(~length=count, index =>
    Int.toString(index + 1, ~radix=16)->String.toUpperCase->String.padStart(8, "0")
  )
  let definition: EncounterDefinition.definition<unit> = {
    id: "measure-positions",
    zoneId: Zone("123"),
    triggers: [
      trigger({
        id: "query",
        eventKind: GameLog,
        match: {code: "0038", text: "query"},
        request: _ => Query.actors({actorIds, maxAgeMs: 100.0, timeoutMs: 1000.0}),
        alert: {messageKey: "positions"},
        resolve: ({query}) => {
          let positions = Query.positions(query)->Option.getOrThrow
          {count: positions->Array.length}
        },
      }),
    ],
  }
  let catalog = "[messages]\npositions=\"{{count}} actors\""
  let registration = EncounterCompiler.compileEncounter(
    EncounterDefinition.compilerInput(definition),
    None,
    {en: catalog, ko: catalog},
  )
  {
    name: "positions-" ++ Int.toString(count),
    registration,
    cycleMs: 1000.0,
    cycles: count == 629 ? 300 : 1000,
    alertsPerCycle: 1,
    steps: [
      log(0.0, "Territory 01:123:Query"),
      echo(1.0, "query"),
      {at: 2.0, input: state => replyFrom(state, actorIds)},
      control(3.0, "reset"),
    ],
  }
}

let scenarios = (captured): array<scenario> => [
  {
    name: "summerford",
    registration: prepare(SummerfordEncounter.encounter)(assets("00-misc/summerford-test")),
    cycleMs: 17000.0,
    cycles: 5000,
    alertsPerCycle: 1,
    steps: [
      log(0.0, "Territory 01:86:Summerford"),
      echo(1.0, "testNetRegexTimeline"),
      log(500.0, "ChatLog 00:001D::You poke the striking dummy."),
      echo(2001.0, "sf sync"),
      echo(3500.0, "sf left"),
    ]
    // Captured text is reproduced inside the same synthetic clock.
    ->Array.concat(captured->Array.map(line => logLine(4000.0, line)))
    ->Array.concat([
      echo(6500.0, "sf merge"),
      echo(9500.0, "sf cycle"),
      echo(14000.0, "sf exit"),
      echo(16000.0, "sf finish"),
    ]),
  },
  {
    name: "r1n",
    registration: prepare(R1nEncounter.encounter)(assets("07-dt/raids/r1n")),
    cycleMs: 20000.0,
    cycles: 1000,
    alertsPerCycle: 3,
    steps: [
      log(0.0, "Territory 01:4C9:Black Cat"),
      log(1.0, "260 104:0:1:0:1"),
      log(2.0, "ChangePrimaryPlayer 02:10FF0001:Player"),
      log(10.0, "271 10F:40000001:0:00:00:95:105:0"),
      log(20.0, "StartsCasting 14:40000001:Black Cat:996B:Mouser:E0000000::1.50:0:0:0:0"),
      control(220.0, "tick"),
      log(300.0, "StartsCasting 14:40000001:Black Cat:9309:Paw:E0000000::1.50:0:0:0:0"),
      log(400.0, "StartsCasting 14:40000001:Black Cat:9340:Scratch:E0000000::1.50:0:0:0:0"),
      control(17000.0, "tick"),
      control(19000.0, "reset"),
    ],
  },
  queryScenario(48),
  queryScenario(629),
]

let countStep = (counters: counters, session: SessionFrame.t) => {
  same(session.contentFailures->Array.length, 0, "Measured content must not fail silently")
  counters.records = counters.records + 1
  counters.alerts = counters.alerts + session.alerts->Array.length
  counters.peakPendingAlerts = max(counters.peakPendingAlerts, session.pending->Array.length)
  counters.peakRuleTasks = max(counters.peakRuleTasks, session.logRuleTasks->Array.length)
  counters.peakPositionRequests = max(
    counters.peakPositionRequests,
    session.positionRequests->Array.length,
  )
}

let run = (scenario, cycles, samples) => {
  let {registration} = scenario
  let route: Router.route = {
    id: registration.id,
    zoneIds: registration.zoneIds,
    encounter: raw(registration.encounter),
  }
  let state = ref(Router.create([route], sourceId, None))
  let counters: counters = {
    records: 0,
    alerts: 0,
    peakPendingAlerts: 0,
    peakRuleTasks: 0,
    peakPositionRequests: 0,
  }
  for repeat in 0 to cycles - 1 {
    scenario.steps->Array.forEach(step => {
      let current = state.contents
      let input = order(
        Dict.make(),
        step.input(current),
        {
          elapsedMs: Int.toFloat(repeat) *. scenario.cycleMs +. step.at,
          sequence: counters.records,
          sourceId,
        },
      )
      let start = now()
      let next = Router.router.step(current, input).state
      let elapsed = now() -. start
      samples->Option.forEach(samples => samples->sample(counters.records, elapsed))
      state := next
      countStep(counters, next.session)
    })
  }
  let session = state.contents.session
  require(
    counters.alerts >= cycles * scenario.alertsPerCycle,
    "Every cycle must exercise its expected output",
  )
  same(session.logRuleTasks->Array.length, 0, "A closed cycle must not retain pending work")
  let scopes =
    session.structured->Option.mapOr(0, timeline =>
      timelineFrame(timeline.frame).scopes->Array.length
    )
  same(scopes, 0, "A closed cycle must not retain timeline scopes")
  counters
}

let round = value => Math.round(value)->Float.toInt
let us = (samples, index) => round(samples->at(index)->Option.getOr(0.0) *. 1000.0)
let quantileUs = (samples, percentile) =>
  us(samples, Math.ceil(Int.toFloat(samples->size) *. percentile)->Float.toInt - 1)

let measure = (scenario, captured): measurement => {
  run(scenario, 50, None)->ignore
  let samples = latencies(scenario.cycles * scenario.steps->Array.length)
  gc->Option.forEach(gc => gc())
  let before = memoryUsage()
  let cpuBefore = cpuUsage()
  let start = now()
  let counters = run(scenario, scenario.cycles, Some(samples))
  let wallMs = now() -. start
  let cpu = cpuUsage(~before=cpuBefore)
  gc->Option.forEach(gc => gc())
  let after = memoryUsage()
  samples->sort
  let capturedRecordsPerCycle = scenario.name == "summerford" ? captured : 0
  {
    scenario: scenario.name,
    runtime: bunVersion->Option.mapOr(nodeVersion, version => "Bun " ++ version),
    input: capturedRecordsPerCycle > 0
      ? "synthetic controls and captured logs"
      : "synthetic ordered replay",
    records: counters.records,
    alerts: counters.alerts,
    peakPendingAlerts: counters.peakPendingAlerts,
    peakRuleTasks: counters.peakRuleTasks,
    peakPositionRequests: counters.peakPositionRequests,
    wallMs: round(wallMs),
    cpuMs: round((cpu.user +. cpu.system) /. 1000.0),
    recordsPerSecond: round(Int.toFloat(counters.records) /. wallMs *. 1000.0),
    stepP50Us: quantileUs(samples, 0.5),
    stepP95Us: quantileUs(samples, 0.95),
    stepMaxUs: us(samples, -1),
    heapDeltaBytes: after.heapUsed -. before.heapUsed,
    rssDeltaBytes: after.rss -. before.rss,
    gcAvailable: gc->Option.isSome,
    capturedRecordsPerCycle,
  }
}

if main {
  let {positionals} = parseArgs({"allowPositionals": true})
  let captured = switch positionals {
  | [] => []
  | [path] => read(path)->String.trim->String.splitByRegExp(/\r?\n/u)->Array.keepSome
  | _ => JsError.throwWithMessage("Usage: bun run measure:session [capture-path]")
  }
  // Host I/O, rendering and real reply latency are outside this run.
  scenarios(captured)->Array.forEach(scenario =>
    stdout(json(measure(scenario, captured->Array.length)) ++ "\n")
  )
}
