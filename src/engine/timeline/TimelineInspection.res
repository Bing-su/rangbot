type source = TimelineDocument.source
let rawSource = text => TimelineDocument.Text(text)

type authored = {line: int, path: string, relativeMs: float}
type sync = {kind: string, fields: TimelineScopes.signalFields, startMs: float, endMs: float}
type exit = {target: string, atMs: float}
type row = {
  key: string,
  owner: option<string>,
  id: string,
  name: string,
  authored: authored,
  atMs: float,
  durationMs: float,
  syncs: array<sync>,
  exits: array<exit>,
}

type rowIdentity = (option<string>, string)
@val @scope("JSON") external rowKey: rowIdentity => string = "stringify"

let projectRows = document => {
  let phases = document->TimelinePlan.scopeDocument->TimelineScopes.phases
  TimelinePlan.eventDefinitions(document)->Array.map(({event, phase}) => {
    let owner = phase->Option.map(phase => phase.id)
    let syncs = event.syncs->Array.map(sync => {
      let atMs = sync.atMs->Option.getOr(event.atMs)
      let {startMs, endMs} = TimelineTime.windowBoundsAt(
        TimelineScopes.signalTiming(sync),
        Some(atMs),
      )
      {kind: sync.kind, fields: sync.fields, startMs, endMs}
    })
    let exits = phases->Array.flatMap(next =>
      next.after
      ->Array.filter(after => Some(after.from) == owner)
      ->Array.map(after => {target: next.id, atMs: after.atMs})
    )
    {
      key: rowKey((owner, event.id)),
      owner,
      id: event.id,
      name: event.name,
      authored: {
        line: event.sourceLine,
        path: event.id->String.split("/")->Array.slice(~start=0, ~end=-1)->Array.join(" / "),
        relativeMs: event.authoredAtMs,
      },
      atMs: event.atMs,
      durationMs: event.durationMs,
      syncs,
      exits,
    }
  })
}

type plan = {document: TimelinePlan.timeline, rows: array<row>}

let inspect = input => {
  let document = TimelineDocument.read(input)
  {document, rows: projectRows(document)}
}

type trace = {
  atMs: float,
  sourceEventIndex: option<float>,
  kind: string,
  fields: dict<string>,
  phase: option<string>,
  changedPhase: bool,
  corrected: bool,
  cancelled: array<TimelineState.cancellation>,
  diagnostics: array<TimelineState.diagnostic>,
  operations: array<TimelineState.operation>,
}
type replay = {
  frame: TimelineState.frame,
  trace: array<trace>,
  finalOperations: array<TimelineState.operation>,
}

let traceRecording = (document, recording, cutoffMs) => {
  let trace = []
  let frame = TimelineRecording.run(document, recording, cutoffMs, ~trace=true, (
    previous,
    next,
    observation,
  ) =>
    observation->Option.forEach(observation => {
      let corrected =
        next.clocks->Array.some(
          clock =>
            previous.clocks->Array.some(
              old => old.id == clock.id && old.originMs != clock.originMs,
            ),
        )
      let cancelled =
        next.cancelledScopes->Array.filter(
          scope => !(previous.cancelledScopes->Array.some(old => old.id == scope.id)),
        )
      trace->Array.push({
        atMs: observation.atMs,
        sourceEventIndex: observation.sourceEventIndex,
        kind: observation.kind,
        fields: observation.fields,
        phase: next.phaseId,
        changedPhase: previous.phaseId != next.phaseId,
        corrected,
        cancelled,
        diagnostics: next.diagnostics,
        operations: next.trace,
      })
    })
  )
  {frame, trace, finalOperations: frame.trace}
}

let replayValidated = (source, recording, cutoffMs) =>
  traceRecording(TimelineDocument.read(source), recording, cutoffMs)

let replay = (source, input, cutoffMs) => {
  let recording = TimelineRecordingCodec.parseInput(input)
  replayValidated(source, recording, cutoffMs)
}

type encoder

@new external createEncoder: unit => encoder = "TextEncoder"
@send external encode: (encoder, string) => Uint8Array.t = "encode"
@val @scope(("crypto", "subtle"))
external digest: (@as("SHA-256") _, Uint8Array.t) => promise<ArrayBuffer.t> = "digest"
@val @scope("Array") external bytes: Uint8Array.t => array<int> = "from"
@send external toHex: (int, @as(16) _) => string = "toString"

let sourceSha256 = async source =>
  switch TimelineDocument.sourceForHash(source) {
  | SavedHash({sha256}) => sha256
  | SourceText(text) =>
    let buffer = await digest(encode(createEncoder(), text))
    buffer
    ->Uint8Array.fromBuffer
    ->bytes
    ->Array.map(byte => byte->toHex->String.padStart(2, "0"))
    ->Array.join("")
  }
