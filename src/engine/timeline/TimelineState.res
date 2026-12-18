type clockOrigin = | @as("observed") Observed | @as("scheduled") Scheduled
type clockState = {
  id: string,
  mutable originMs: float,
  mutable originBasis: clockOrigin,
  mutable elapsedBeforeCorrectionMs?: float,
}
type clock = clockState

type scopeState = {
  id: string,
  clockId: string,
  offsetMs: float,
  activatedAtMs: float,
  parentId: option<string>,
  resumeAtMs: float,
  mutable joinedChoiceId?: string,
  mutable sequenceId?: string,
  mutable entrySyncs?: array<TimelineScopes.signal>,
  mutable phaseSyncs?: array<TimelineScopes.timedSignal>,
}
type scope = scopeState

type pointStatus = | @as("pending") Pending | @as("emitted") Emitted | @as("skipped") Skipped
type point = {beforeMs: float, bindingId: option<string>, mutable status: pointStatus}
type occurrenceState = {
  id: string,
  scopeId: string,
  definition: TimelineScopes.event,
  points: array<point>,
}
type occurrence = occurrenceState

type branchExecution = {
  id: string,
  scopeId: string,
  definition: TimelineScopes.branch,
  mutable status: BranchWindow.status,
  mutable childId: option<string>,
}
type loopStatus =
  | @as("waiting") Waiting
  | @as("running") Running
  | @as("exited") Exited
  | @as("blocked") Blocked
type loopExecution = {
  id: string,
  scopeId: string,
  definition: TimelineScopes.loop,
  openingSyncs: array<TimelineScopes.signal>,
  mutable status: loopStatus,
  mutable iteration: int,
  mutable bodyId: option<string>,
  mutable missedExit: bool,
}
type selection = {id: string, branchId: string, mutable optionId: option<string>}

type operationKind =
  | @as("transition") Transition
  | @as("sync") Sync
  | @as("cancel") Cancel
  | @as("skip") Skip
type operation = {
  atMs: float,
  inputSequence: option<float>,
  kind: operationKind,
  id: string,
  previousOriginMs?: float,
  originMs?: float,
}
type cue = {
  eventId: string,
  occurrenceId: string,
  scopeId: string,
  atMs: float,
  dueMs: float,
  eventDueMs: float,
  bindingId: option<string>,
  beforeMs: float,
}
type diagnosticKind =
  | @as("ambiguous") Ambiguous
  | @as("skipped") SkippedCue
  | @as("unresolved") Unresolved
  | @as("violation") Violation
type diagnostic = {kind: diagnosticKind, id: string}
type faultKind = | @as("ambiguous") AmbiguousState | @as("violation") StateViolation
type fault = {kind: faultKind, id: string}

type cancellation = {id: string, atMs: float}
type completed = {id: string, eventId: string, atMs: float}

type timelineFrame = {
  traceEnabled: bool,
  mutable trace: array<operation>,
  mutable inputSequence: option<float>,
  document: TimelinePlan.timeline,
  bindings: TimelinePlan.bindings,
  mutable atMs: float,
  mutable generation: int,
  mutable serial: int,
  mutable running: bool,
  mutable awaitingSync: bool,
  mutable timelineError: option<fault>,
  mutable cleared: bool,
  mutable phaseId: option<string>,
  mutable clocks: array<clockState>,
  mutable scopes: array<scopeState>,
  mutable occurrences: array<occurrenceState>,
  mutable closedCompletions: array<completed>,
  mutable branches: array<branchExecution>,
  mutable history: array<selection>,
  mutable loops: array<loopExecution>,
  mutable cues: array<cue>,
  mutable diagnostics: array<diagnostic>,
  mutable cancelledScopes: array<cancellation>,
}
type frame = timelineFrame
type transaction = frame

type activeScopes = {root: option<scope>, phase: option<scope>}

let activeScopes = (frame: frame) => {
  let root = frame.scopes->Array.find(owner => Option.isNone(owner.parentId))
  let phase =
    root->Option.flatMap(root => frame.scopes->Array.find(owner => owner.parentId == Some(root.id)))
  {root, phase}
}

type budget = {mutable remaining: int}
type predictionOrigin =
  | @as("observed") ObservedOrigin
  | @as("scheduled") ScheduledOrigin
  | @as("unknown") UnknownOrigin
type predictionRoute =
  | @as("common") Common | @as("selected") Selected | @as("unresolved") UnresolvedRoute
type iteration = {id: string, iteration: int, total: option<int>, scheduled: bool}
type upcomingRow = {
  mutable loop?: iteration,
  mutable previewPhaseScopeId?: string,
  originBasis: predictionOrigin,
  route: predictionRoute,
  active: bool,
  durationMs: float,
  eventId: string,
  occurrenceId: string,
  progress: float,
  remainingMs: float,
  scopeId: string,
}

let clock = (frame: frame, id): clock =>
  switch frame.clocks->Array.find(clock => clock.id == id) {
  | Some(clock) => clock
  | None => JsError.throwWithMessage("Missing clock: " ++ id)
  }

let scope = (frame: frame, id): scope =>
  switch frame.scopes->Array.find(scope => scope.id == id) {
  | Some(scope) => scope
  | None => JsError.throwWithMessage("Missing scope: " ++ id)
  }

let localTime = (frame: frame, owner: scope) => frame.atMs -. clock(frame, owner.clockId).originMs

let activationPoint = (frame: frame, owner: scope, offsetMs) =>
  owner.activatedAtMs == frame.atMs &&
  offsetMs == owner.resumeAtMs &&
  localTime(frame, owner) == owner.offsetMs +. owner.resumeAtMs

type fightIdentity = (string, int)
@val @scope("JSON") external scopeKey: fightIdentity => string = "stringify"

// Ownership includes the pull number so a wipe cannot also cancel a new fight.
let fightScopeId = (frame: frame) => {
  let key = ("fight", frame.generation)
  scopeKey(key)
}

let rec latestOptionId = (history, branchId, index) =>
  if index < 0 {
    None
  } else {
    switch history->Array.get(index) {
    | Some(choice) if choice.branchId == branchId =>
      // An unresolved execution supersedes any earlier selection for this branch.
      choice.optionId
    | _ => latestOptionId(history, branchId, index - 1)
    }
  }

let requirements = (frame: frame, option: TimelineScopes.branchOption) =>
  option.requires
  ->Array.map(((branchId, optionId)) =>
    latestOptionId(frame.history, branchId, frame.history->Array.length - 1)->Option.map(selected =>
      selected == optionId
    )
  )
  ->BranchWindow.requirements

@val @scope("Math") external absolute: float => float = "abs"
@val @scope("Number") external maxSafeInteger: float = "MAX_SAFE_INTEGER"

let dueTime = (frame, occurrence: occurrence) => {
  let owner = scope(frame, occurrence.scopeId)
  let dueMs = clock(frame, owner.clockId).originMs +. owner.offsetMs +. occurrence.definition.atMs
  if absolute(dueMs) > maxSafeInteger {
    JsError.RangeError.throwWithMessage("Predicted timeline time is outside the safe range")
  }
  dueMs
}

type timedEntry = {
  joinedChoiceId: option<string>,
  phaseIndex: int,
  afterMs: float,
  entrySyncs: array<TimelineScopes.signal>,
}
@get external timedEntries: TimelinePlan.timeline => dict<timedEntry> = "scheduledPhases"
@val @scope("Object") external hasOwnEntry: (dict<timedEntry>, string) => bool = "hasOwn"

type scheduledPhase = {
  phase: TimelineScopes.phase,
  joinedChoiceId: option<string>,
  afterMs: float,
  entrySyncs: array<TimelineScopes.signal>,
}

let scheduledPhase = (document, from) =>
  switch from {
  | Some(from) if hasOwnEntry(timedEntries(document), from) =>
    let missing = () => JsError.throwWithMessage("Missing scheduled phase for " ++ from)
    switch timedEntries(document)->Dict.get(from) {
    | None => missing()
    | Some(entry) =>
      let phases = document->TimelinePlan.scopeDocument->TimelineScopes.phases
      switch phases->Array.get(entry.phaseIndex) {
      | None => missing()
      | Some(phase) =>
        Some({
          phase,
          joinedChoiceId: entry.joinedChoiceId,
          afterMs: entry.afterMs,
          entrySyncs: entry.entrySyncs,
        })
      }
    }
  | _ => None
  }

type phaseDeadline = {...scheduledPhase, dueMs: float}

let phaseDeadline = (frame: frame) => {
  let rootId = fightScopeId(frame)
  switch (frame.scopes->Array.find(owner => owner.parentId == Some(rootId)), frame.phaseId) {
  | (Some(owner), Some(phaseId)) =>
    scheduledPhase(frame.document, Some(phaseId))->Option.map(({
      phase,
      joinedChoiceId,
      afterMs,
      entrySyncs,
    }): phaseDeadline => {
      phase,
      joinedChoiceId,
      afterMs,
      entrySyncs,
      dueMs: clock(frame, owner.clockId).originMs +. afterMs,
    })
  | _ => None
  }
}
