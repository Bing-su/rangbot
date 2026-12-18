open TimelineState

@tag("kind")
type input =
  | @as("advance")
  Advance({
      atMs: float,
      sequence: option<float>,
      signals: array<TimelineSignal.observation>,
    })
  | @as("reset") Reset({atMs: float, sequence: option<float>})
  | @as("sourceLost") SourceLost({atMs: float, sequence: option<float>})

type stepOptions = {deferSettlement?: bool, resetBeforeSignals?: bool}

@module("immer") external freeze: (frame, bool) => frame = "freeze"
@module("immer") external produce: (frame, transaction => unit) => frame = "produce"
@val @scope("Number") external isFinite: float => bool = "isFinite"

let create = (document, bindings, traceEnabled) =>
  freeze(
    {
      traceEnabled,
      trace: [],
      inputSequence: None,
      atMs: 0.0,
      bindings,
      branches: [],
      cancelledScopes: [],
      cleared: false,
      closedCompletions: [],
      clocks: [],
      cues: [],
      diagnostics: [],
      document,
      generation: 0,
      history: [],
      loops: [],
      occurrences: [],
      phaseId: None,
      running: false,
      awaitingSync: false,
      timelineError: None,
      scopes: [],
      serial: 0,
    },
    true,
  )

let settleBefore = (frame: transaction, targetMs, budget) => {
  let rec settleDeadlines = () => {
    let nextMs = TimelineSettlement.nextDeadline(frame)
    if nextMs < targetMs && isFinite(nextMs) {
      TimelineLifecycle.spend(budget)
      frame.atMs = max(frame.atMs, nextMs)
      TimelineLifecycle.advancePhase(frame, budget)
      TimelineIterations.prepare(frame, budget, true)
      TimelineBranches.update(frame)
      TimelineSettlement.deliver(frame)
      settleDeadlines()
    }
  }
  settleDeadlines()
  frame.atMs = targetMs
  let cutoff = targetMs -. TimelineCompletions.historyMs
  if frame.closedCompletions->Array.some(item => item.atMs <= cutoff) {
    frame.closedCompletions = frame.closedCompletions->Array.filter(item => item.atMs > cutoff)
  }
  TimelineBranches.update(frame)
}

let processSignal = (frame: transaction, signal, budget) => {
  TimelineBranches.update(frame)
  if !TimelineLifecycle.control(frame, signal) {
    let started = TimelineCorrections.startSequences(frame, signal)
    if !TimelineIterations.acceptExit(frame, signal) {
      let canOpenIterations =
        phaseDeadline(frame)->Option.mapOr(true, deadline => deadline.dueMs > frame.atMs)
      if canOpenIterations {
        // New scopes wait for this timestamp's parent syncs before starting zero-offset loops.
        TimelineIterations.prepare(frame, budget, false)
        TimelineBranches.update(frame)
      }

      // A sync can keep this step active. Let settlement decide which loops to open.
      if (
        !TimelineBranches.choose(frame, signal) &&
        !TimelineCorrections.synchronize(frame, signal, started) &&
        canOpenIterations
      ) {
        TimelineIterations.startEarly(frame, signal, budget)
      }
    }
  }
  TimelineBranches.update(frame)
}

let suspendOnFault = (frame: transaction) => {
  if Option.isNone(frame.timelineError) {
    let fault =
      frame.diagnostics->Array.find(item =>
        (item.kind == Ambiguous && item.id != "sync") || item.kind == Violation
      )
    fault->Option.forEach(item => {
      let root =
        frame.scopes
        ->Array.find(owner => Option.isNone(owner.parentId))
        ->Option.map(owner => owner.id)
      frame.scopes
      ->Array.filter(owner => owner.parentId == root)
      ->Array.forEach(child => TimelineLifecycle.cancel(frame, child.id))
      frame.occurrences = []
      frame.phaseId = None
      frame.timelineError = Some({
        kind: item.kind == Ambiguous ? AmbiguousState : StateViolation,
        id: item.id,
      })

      // Encounter triggers keep their lifecycle owner while timeline work is suspended.
      frame.cues = []
    })
  }
}

let prepareInput = (frame: transaction, sequence) => {
  frame.trace = []
  frame.inputSequence = sequence
  frame.cues = []
  frame.diagnostics = []
  frame.cancelledScopes = []
  frame.cleared = false
}

let clearAt = (frame: transaction, atMs) => {
  frame.atMs = atMs
  TimelineLifecycle.clear(frame)
}

let step = (previous: TimelineState.timelineFrame, input, options) => {
  let atMs = switch input {
  | Advance({atMs}) | Reset({atMs}) | SourceLost({atMs}) => atMs
  }
  if atMs < previous.atMs {
    JsError.throwWithMessage("Timeline clock must not regress")
  }
  produce(previous, frame =>
    switch input {
    | Reset({atMs, sequence}) | SourceLost({atMs, sequence}) =>
      prepareInput(frame, sequence)
      clearAt(frame, atMs)
    | Advance({atMs, sequence, signals}) =>
      prepareInput(frame, sequence)
      let budget = {remaining: 10_000}
      if options.resetBeforeSignals == Some(true) {
        clearAt(frame, atMs)
      } else {
        // Earlier deadlines precede this observation. Equal-time work waits for control and sync.
        settleBefore(frame, atMs, budget)
      }
      suspendOnFault(frame)
      signals->Array.forEach(signal => {
        processSignal(frame, signal, budget)
        suspendOnFault(frame)
      })
      if options.deferSettlement != Some(true) {
        TimelineLifecycle.advancePhase(frame, budget)
        TimelineIterations.prepare(frame, budget, true)
        TimelineBranches.update(frame)
        suspendOnFault(frame)
        TimelineSettlement.deliver(frame)
      }
    }
  )
}
