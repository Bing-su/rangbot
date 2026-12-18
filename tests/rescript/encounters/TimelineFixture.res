module Source = TimelineSourceParity
module Runtime = TimelineRuntime

type fixture = {
  document: TimelinePlan.timeline,
  rows: array<Source.sourceRow>,
  diagnostics: array<unknown>,
}
type section = {id: string, origin: float, end: float}
external jumpTarget: float => unknown = "%identity"
external runtimeFrame: SessionTimelineCues.frame => TimelineState.frame = "%identity"

let load = (name, authored, source) => {
  let (rows, diagnostics) = Source.parseEvents(name ++ ".txt", source)
  {document: TimelineDocument.read(Text(authored)), rows, diagnostics}
}

let equal = (actual, expected) => actual->Vitest.expect->Vitest.equal(expected)
let requireSource = fixture => equal(fixture.diagnostics, [])
let section = (id, origin, end) => {id, origin, end}

let phases = fixture => fixture.document->TimelinePlan.scopeDocument->TimelineScopes.phases
let phase = (fixture, id) =>
  switch phases(fixture)->Array.find(phase => phase.id == id) {
  | Some(phase) => phase
  | None => JsError.throwWithMessage("Missing authored timeline step " ++ id)
  }
let requireSessionFrame = (session: SessionFrame.t) =>
  session.structured->Option.map(current => runtimeFrame(current.frame))->Option.getOrThrow
let ownedEvents = (id, definitions: array<TimelineScopes.event>) => {
  let prefix = id ++ "/"
  definitions->Array.filter(event =>
    event.id->String.startsWith(prefix) &&
      !(event.id->String.slice(~start=prefix->String.length)->String.includes("/"))
  )
}
let rowsIn = (rows: array<Source.sourceRow>, origin, end) =>
  rows->Array.filter(row => row.atMs >= origin && row.atMs < end)
let withoutWipe = (rows: array<Source.sourceRow>) =>
  rows->Array.filter(row => !Source.jumpsToStart(row))
let withoutJump = (rows: array<Source.sourceRow>) =>
  rows->Array.filter(row => row.jump->Option.isNone)
let withoutTransition = (rows: array<Source.sourceRow>, origin) =>
  rows->Array.map(row =>
    (origin > 0.0 && row.atMs == origin) || row.jump->Option.isSome ? {...row, signal: None} : row
  )
let withoutEntry = (rows: array<Source.sourceRow>, atMs) =>
  switch rows->Array.get(0) {
  | Some(head) if atMs > 0.0 && head.atMs == atMs =>
    [{...head, signal: None}]->Array.concat(rows->Array.slice(~start=1))
  | _ => rows
  }
let schedule = (fixture, id, origin, rows) =>
  Source.scheduleMatches(rows, Source.phaseBody(phase(fixture, id)), origin)

let idle = fixture => Runtime.create(fixture.document, None, None)
let advance = (frame, atMs) => TimelineReplay.advance(frame, atMs, None, None)
let observe = (frame, atMs, kind, fields) =>
  TimelineReplay.advance(frame, atMs, Some(kind), Some(fields))
let action = (frame, atMs, kind, source, id) =>
  observe(frame, atMs, kind, Dict.fromArray([("id", id), ("source", source)]))
let ability = (frame, atMs, source, id) => action(frame, atMs, "Ability", source, id)
let cast = (frame, atMs, source, id) => action(frame, atMs, "StartsUsing", source, id)
let combat = (frame, atMs) =>
  observe(frame, atMs, "InCombat", Dict.fromArray([("inGameCombat", "1"), ("isGameEntering", "1")]))
let pull = fixture => combat(idle(fixture), 0.0)
let wipe = (frame, atMs) =>
  observe(frame, atMs, "ActorControl", Dict.fromArray([("command", "4000000F")]))

let system = (frame, atMs, id, params) =>
  observe(frame, atMs, "SystemLogMessage", Dict.fromArray([("id", id)]->Array.concat(params)))
let seal = (frame, atMs, value) => system(frame, atMs, "7DC", [("param1", value)])
let wipeArena = (frame, atMs) => system(frame, atMs, "7DE", [])

let project = (frame, horizonMs, maxRows) => Runtime.project(frame, {horizonMs, maxRows})
let forecastRows = (frame, horizonMs, maxRows) => project(frame, horizonMs, maxRows).rows
let event = (rows: array<TimelineState.upcomingRow>, id) =>
  rows->Array.find(row => row.eventId == id)
let predicted = (rows: array<TimelineState.upcomingRow>, id, remainingMs) =>
  equal(rows->Array.some(row => row.eventId == id && row.remainingMs == remainingMs), true)
