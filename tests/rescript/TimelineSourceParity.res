module Timeline = TimelineScopes

type sourceSignal = {kind: string, fields: dict<array<string>>}
type jump = {kind: string, target: unknown}

type sourceRow = {
  id: string,
  kind: string,
  name: string,
  atMs: float,
  durationMs: float,
  beforeMs: float,
  afterMs: float,
  signal: option<sourceSignal>,
  jump: option<jump>,
  visible: bool,
}

type parsed = {rows: array<sourceRow>, diagnostics: array<unknown>}
type source = {path: string, source: string}
type document = {phases: array<Timeline.phase>}
type comparedSignal = {
  kind: string,
  fields: dict<array<string>>,
  atMs: option<float>,
  beforeMs: float,
  afterMs: option<float>,
}
type comparedRow = {
  name: string,
  atMs: float,
  durationMs: float,
  syncs: array<comparedSignal>,
}
type body = {events: array<Timeline.event>, syncs: array<Timeline.timedSignal>}
type stepBounds = {opening: string, rotation: string, origin: float, start: float, end: float}
type stepExit = {from: string, atMs: float}

@module("$project/scripts/cactbot/TimelineParser.res.js")
external parse: source => parsed = "parseTimeline"
external timelineDetails: TimelineCompiler.plan => document = "%identity"
let read = text => TimelineDocument.readPlan(Text(text))->timelineDetails
@val @scope("Object") external entries: dict<'value> => array<(string, 'value)> = "entries"
@val @scope("Object") external fromEntries: array<(string, 'value)> => dict<'value> = "fromEntries"
external phaseBody: Timeline.phase => body = "%identity"
external loopBody: Timeline.loop => body = "%identity"
external startTarget: float => unknown = "%identity"

type authored = Timeline.signal
type phases = array<Timeline.phase>

let authoredSignal = (signal: authored): comparedSignal => {
  kind: signal.kind,
  fields: signal.fields
  ->entries
  ->Array.map(((name, condition)) => {
    let values = switch condition {
    | Literal({values}) | Regex({values}) => values
    }
    (name, values)
  })
  ->fromEntries,
  atMs: signal.atMs,
  beforeMs: signal.beforeMs,
  afterMs: signal.afterMs,
}

let sourceSignals = (row: sourceRow, origin) =>
  row.signal->Option.mapOr([], signal => [
    {
      kind: signal.kind,
      fields: signal.fields,
      atMs: Some(row.atMs -. origin),
      beforeMs: row.beforeMs,
      afterMs: Some(row.afterMs),
    },
  ])

let scheduleMatches = (rows: array<sourceRow>, body: body, offset) => {
  let actual: array<comparedRow> = body.events->Array.map(event => {
    name: event.name,
    atMs: event.atMs,
    durationMs: event.durationMs,
    syncs: event.syncs->Array.map(authoredSignal),
  })
  let expected: array<comparedRow> =
    rows
    ->Array.filter(row => row.visible)
    ->Array.map(row => {
      name: row.name,
      atMs: row.atMs -. offset,
      durationMs: row.durationMs,
      syncs: sourceSignals(row, offset),
    })
  actual->Vitest.expect->Vitest.equal(expected)
  body.syncs
  ->Array.map(sync => authoredSignal(sync.signal))
  ->Vitest.expect
  ->Vitest.equal(
    rows->Array.filter(row => !row.visible)->Array.flatMap(row => sourceSignals(row, offset)),
  )
}

let repeatingStepMatches = (
  rows: array<sourceRow>,
  phases: array<Timeline.phase>,
  bounds: stepBounds,
) => {
  let opening = phases->Array.find(phase => phase.id == bounds.opening)
  let rotation = phases->Array.find(phase => phase.id == bounds.rotation)
  let first = rows->Array.find(row => row.atMs == bounds.start)
  let closing = rows->Array.find(row => row.atMs == bounds.end)
  switch (opening, rotation, first, closing) {
  | (Some(opening), Some(rotation), Some(first), Some(closing)) =>
    scheduleMatches(
      rows->Array.filter(row => row.atMs > bounds.origin && row.atMs < bounds.start),
      phaseBody(opening),
      bounds.origin,
    )
    let body =
      [{...first, signal: None}]->Array.concat(
        rows->Array.filter(row =>
          row !== first && row.atMs >= bounds.start && row.atMs < bounds.end
        ),
      )
    scheduleMatches(body, phaseBody(rotation), bounds.start)
    rotation.enter
    ->Array.map(signal => signal.from)
    ->Vitest.expect
    ->Vitest.equal([bounds.opening, bounds.rotation])
    rotation.enter
    ->Array.map(authoredSignal)
    ->Vitest.expect
    ->Vitest.equal(
      sourceSignals(first, bounds.origin)->Array.concat(sourceSignals(closing, bounds.start)),
    )
    let exits: array<stepExit> = [
      {from: bounds.opening, atMs: bounds.start -. bounds.origin},
      {from: bounds.rotation, atMs: bounds.end -. bounds.start},
    ]
    rotation.after->Vitest.expect->Vitest.equal(exits)
  | _ => JsError.throwWithMessage("Missing repeating schedule or anchors for " ++ bounds.rotation)
  }
}

let parseEvents = (path, source) => {
  let result = parse({path, source})
  (result.rows->Array.filter(row => row.kind == "event"), result.diagnostics)
}
let phases = authored => read(authored).phases
let jumpsToStart = (row: sourceRow) =>
  row.jump->Option.mapOr(false, jump => jump.target === startTarget(0.0))
