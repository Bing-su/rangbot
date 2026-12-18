@unboxed type pattern = Message(string) | Pattern(RegExp.t)
type scheduled = (string, float)

@send external toThrow: (Vitest.matcher, pattern) => unit = "toThrow"
@send external anyError: Vitest.matcher => unit = "toThrow"
@get external not: Vitest.matcher => Vitest.matcher = "not"
@val @scope("JSON") external json: 'value => string = "stringify"

let equal = (actual, expected) => actual->Vitest.expect->Vitest.equal(expected)
let partial = (actual, expected) => actual->Vitest.expect->Vitest.matches(expected)
let rejects = (run, expected) => run->Vitest.expect->toThrow(expected)
let compiles = run => run->Vitest.expect->not->anyError
let read = text => TimelineDocument.read(Text(text))
let initial = document => TimelineRuntime.create(document, None, None)
let input = (frame, atMs, signals) => {
  let step = TimelineExecution.Advance({atMs, sequence: None, signals})
  TimelineRuntime.step(frame, EncounterCompiler.unknown(step), None)
}
let ability = (id): TimelineSignal.observation => {kind: "Ability", fields: dict{"id": id}}
let tick = (frame, atMs) => input(frame, atMs, [])
let hit = (frame, atMs, id) => input(frame, atMs, [ability(id)])
let hits = (frame, atMs, ids) => input(frame, atMs, ids->Array.map(ability))
let observe = (frame, atMs, kind) => input(frame, atMs, [{kind, fields: Dict.make()}])
let observations = (frame, atMs, kinds) =>
  input(
    frame,
    atMs,
    kinds->Array.map((kind): TimelineSignal.observation => {kind, fields: Dict.make()}),
  )
let begin = document => initial(document)->hit(0.0, "START")
let reset = (frame, atMs) => {
  let step = TimelineExecution.Reset({atMs, sequence: None})
  TimelineRuntime.step(frame, EncounterCompiler.unknown(step), None)
}
let upcoming = (frame, maxRows) => TimelineRuntime.upcoming(frame, Int.toFloat(maxRows))
let project = (frame, horizonMs, maxRows) =>
  TimelineRuntime.project(frame, {horizonMs, maxRows: Int.toFloat(maxRows)})
let due = (frame: TimelineState.frame) =>
  frame.cues->Array.map((cue): scheduled => (cue.eventId, cue.dueMs))
let cues = (frame: TimelineState.frame) => frame.cues->Array.map(cue => cue.eventId)
let cue = (frame: TimelineState.frame, id) => frame.cues->Array.find(cue => cue.eventId == id)
let firstCue = (frame: TimelineState.frame) => frame.cues->Array.get(0)
let fromFirst = (rows: array<TimelineState.upcomingRow>) =>
  rows->Array.get(0)->Option.map(row => row.remainingMs)
let remaining = (rows: array<TimelineState.upcomingRow>, id) =>
  rows->Array.find(row => row.eventId == id)->Option.map(row => row.remainingMs)
let lookup = (frame, maximum) =>
  upcoming(frame, maximum)->Array.map(row => (row.eventId, row.remainingMs))->Dict.fromArray
let projection = (rows: array<TimelineState.upcomingRow>) =>
  rows->Array.map(row => (row.eventId, row.remainingMs))
let clockOrigin = (frame: TimelineState.frame) =>
  frame.scopes
  ->Array.find(scope => scope.parentId->Option.isSome)
  ->Option.flatMap(scope => frame.clocks->Array.find(clock => clock.id == scope.clockId))
  ->Option.map(clock => clock.originMs)
let events = frame =>
  TimelineDisplay.timelineDisplay(frame)->Array.filter(row => TimelineDisplay.kind(row) == "event")
let choices = frame =>
  TimelineDisplay.timelineDisplay(frame)->Array.filter(row => TimelineDisplay.kind(row) == "choice")
let phases = document => document->TimelinePlan.scopeDocument->TimelineScopes.phases
let phase = (document, id) =>
  phases(document)->Array.find(phase => phase.id == id)->Option.getOrThrow
let matchValues = (signal: TimelineScopes.signal, field) =>
  signal.fields
  ->Dict.get(field)
  ->Option.map(value =>
    switch value {
    | TimelineScopes.Literal({values}) | Regex({values}) => values
    }
  )
