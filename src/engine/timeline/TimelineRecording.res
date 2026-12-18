open TimelineRecordingCodec

@val @scope("Number") external isFinite: float => bool = "isFinite"

let run = (document, recording, cutoffMs, ~trace=false, onFrame) => {
  let initial = TimelineRuntime.create(document, None, Some({trace: trace}))
  if !isFinite(cutoffMs) || cutoffMs < 0.0 || cutoffMs > recording.endMs {
    JsError.throwWithMessage("Cutoff is outside recording")
  }
  let rec play = (frame, index) =>
    switch recording.observations->Array.get(index) {
    | Some(observation) if observation.atMs <= cutoffMs =>
      let atMs = observation.atMs
      // Deliver each observation separately while keeping equal-time deadlines pending.
      let deferSettlement = switch recording.observations->Array.get(index + 1) {
      | Some(next) => next.atMs == atMs
      | None => false
      }
      let next = TimelineRuntime.step(
        frame,
        TimelineExecution.Advance({
          atMs,
          sequence: Some(Int.toFloat(index)),
          signals: [{kind: observation.kind, fields: observation.fields}],
        }),
        Some({deferSettlement: deferSettlement}),
      )
      onFrame(frame, next, Some(observation))
      play(next, index + 1)
    | _ =>
      let settled = TimelineRuntime.step(
        frame,
        TimelineExecution.Advance({atMs: cutoffMs, sequence: None, signals: []}),
        None,
      )
      onFrame(frame, settled, None)
      settled
    }
  play(initial, 0)
}

type event = {eventId: string, atMs: float}
type phase = {phaseId: option<string>, atMs: float}
type diagnostic = {kind: TimelineState.diagnosticKind, id: string, sourceEventIndex: option<float>}
type replay = {
  frame: TimelineState.frame,
  events: array<event>,
  phases: array<phase>,
  diagnostics: array<diagnostic>,
}

let replayRecording = (document, recording, cutoffMs) => {
  let events = []
  let phases = []
  let diagnostics = []
  let frame = run(document, recording, cutoffMs, (previous, next, observation) => {
    if next.phaseId != previous.phaseId {
      phases->Array.push({phaseId: next.phaseId, atMs: next.atMs})
    }
    next.cues->Array.forEach(cue =>
      events->Array.push({eventId: cue.eventId, atMs: cue.eventDueMs})
    )
    let sourceEventIndex = observation->Option.flatMap(observation => observation.sourceEventIndex)
    next.diagnostics->Array.forEach(item =>
      diagnostics->Array.push({kind: item.kind, id: item.id, sourceEventIndex})
    )
  })
  {frame, events, phases, diagnostics}
}

type replayInput = (TimelinePlan.timeline, TimelineRecordingCodec.input, option<float>) => replay

let replayTimelineRecording: replayInput = (document, input, cutoffMs) => {
  let recording = parseInput(input)
  replayRecording(document, recording, cutoffMs->Option.getOr(recording.endMs))
}
