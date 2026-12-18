module Input = SessionInput
module Session = CombatSession

type state = {session: SessionFrame.t, sourceId: string}
type resultKind =
  | @as("processed") Processed
  | @as("skippedImport") SkippedImport
  | @as("discontinuity") Discontinuity
type result = {outcome: resultKind, state: state, input: Input.t}

type input = {
  elapsedMs: float,
  sequence: float,
  kind: string,
  sourceId: string,
  imported?: bool,
}
type codec<'value>
@module("./OrderedInputCodec.res.js") external protocol: codec<input> = "inputProtocol"
@module("./OrderedInputCodec.res.js") external source: codec<string> = "sourceIdentifier"
@send external parse: (codec<'value>, unknown) => 'value = "parse"
@module("es-toolkit") external omit: (input, array<string>) => Input.raw = "omit"
external rawValue: 'value => unknown = "%identity"
external cursor: SessionFrame.t => InputOrder.cursor = "%identity"
external clock: input => InputOrder.observation = "%identity"

type constructor = (unknown, string, option<ReplayRecording.context>) => state
let create: constructor = (encounter, sourceId, context) => {
  let session = Session.create(encounter, context)
  {session, sourceId: parse(source, rawValue(sourceId))}
}
let advance = (state, outcome, input) => {
  let prepared = Input.prepare(input)
  {
    outcome,
    input: prepared,
    state: {session: Session.stepPrepared(state.session, prepared), sourceId: state.sourceId},
  }
}
let process = (state, event) =>
  if event.kind == "log" || event.kind == "overlayEvent" {
    if event.imported == Some(true) {
      advance(
        state,
        SkippedImport,
        {
          kind: "tick",
          elapsedMs: event.elapsedMs,
          sequence: event.sequence,
        },
      )
    } else {
      advance(state, Processed, omit(event, ["sourceId", "imported"]))
    }
  } else {
    advance(state, Processed, omit(event, ["sourceId"]))
  }

let step = (state: state, raw) => {
  let event = parse(protocol, raw)
  if event.sourceId != state.sourceId {
    JsError.throwWithMessage("Unexpected input source")
  }
  switch InputOrder.classify(cursor(state.session), clock(event)) {
  | SequenceRegression => JsError.RangeError.throwWithMessage("Input sequence is out of order")
  | Gap =>
    advance(
      state,
      Discontinuity,
      {
        kind: "sourceLost",
        elapsedMs: event.elapsedMs,
        sequence: event.sequence,
      },
    )
  | Ordered | ClockRegression => process(state, event)
  }
}

type api = {create: constructor, step: (state, unknown) => result}
let inputAdapter: api = {create, step}
