open TimelineState
module Definition = TimelineScopes

@val @scope("JSON") external identity: 'a => string = "stringify"

let traceAt = (frame: transaction, kind, id, atMs) => {
  if frame.traceEnabled {
    frame.trace->Array.push({kind, id, atMs, inputSequence: frame.inputSequence})
  }
}

let trace = (frame: transaction, kind, id) => traceAt(frame, kind, id, frame.atMs)

let cuePoints = (bindings: TimelinePlan.bindings, eventId) => {
  let base: point = {beforeMs: 0.0, bindingId: None, status: Pending}
  let authored = bindings->Array.filterMap(binding =>
    if binding.on.eventId->Array.includes(eventId) {
      Some({beforeMs: binding.beforeMs, bindingId: Some(binding.id), status: Pending})
    } else {
      None
    }
  )
  [base]->Array.concat(authored)
}

let addScope = (
  frame: transaction,
  ~id,
  ~clockId,
  ~offsetMs=0.0,
  ~parentId=?,
  ~events: array<Definition.event>,
  ~branches: array<Definition.branch>=[],
  ~loops: array<Definition.loop>=[],
  ~resumeAtMs=0.0,
  (),
) => {
  let owner: scope = {activatedAtMs: frame.atMs, clockId, id, offsetMs, parentId, resumeAtMs}
  frame.scopes->Array.push(owner)
  events->Array.forEach(definition => {
    frame.occurrences->Array.push({
      definition,
      id: identity((frame.generation, id, definition.id)),
      points: cuePoints(frame.bindings, definition.id),
      scopeId: id,
    })
  })
  branches->Array.forEach(definition =>
    frame.branches->Array.push({
      childId: None,
      definition,
      id: identity((id, definition.TimelineScopes.branchKey)),
      scopeId: id,
      status: BranchWindow.Waiting,
    })
  )
  loops->Array.forEach(definition => {
    let openingSyncs =
      definition.loopSyncs
      ->Array.map(sync => sync.signal)
      ->Array.concat(definition.loopEvents->Array.flatMap(event => event.syncs))
      ->Array.filter(signal => signal.atMs == Some(0.0) && signal.beforeMs > 0.0)
    frame.loops->Array.push({
      bodyId: None,
      definition,
      id: identity((id, definition.loopId)),
      iteration: 0,
      missedExit: false,
      openingSyncs,
      scopeId: id,
      status: Waiting,
    })
  })
  owner
}

let cancel = (frame: transaction, id) => {
  trace(frame, Cancel, id)
  let removed = Set.make()
  removed->Set.add(id)
  frame.scopes->Array.forEach(owner =>
    switch owner.parentId {
    | Some(parent) if removed->Set.has(parent) => removed->Set.add(owner.id)
    | _ => ()
    }
  )
  removed->Set.forEach(scopeId =>
    frame.cancelledScopes->Array.push({atMs: frame.atMs, id: scopeId})
  )
  frame.occurrences =
    frame.occurrences->Array.filter(occurrence => {
      if removed->Set.has(occurrence.scopeId) {
        TimelineCompletions.completion(frame, occurrence)->Option.forEach(item =>
          frame.closedCompletions->Array.push(item)
        )
        false
      } else {
        true
      }
    })
  frame.scopes = frame.scopes->Array.filter(owner => !(removed->Set.has(owner.id)))
  frame.branches = frame.branches->Array.filter(item => !(removed->Set.has(item.scopeId)))
  frame.loops = frame.loops->Array.filter(item => !(removed->Set.has(item.scopeId)))
  let used = frame.scopes->Array.map(owner => owner.clockId)->Set.fromArray
  frame.clocks = frame.clocks->Array.filter(item => used->Set.has(item.id))
}

let clear = (frame: transaction) => {
  frame.scopes->Array.forEach(owner => trace(frame, Cancel, owner.id))
  frame.scopes->Array.forEach(owner =>
    frame.cancelledScopes->Array.push({atMs: frame.atMs, id: owner.id})
  )
  frame.cleared = true
  frame.closedCompletions = []
  frame.clocks = []
  frame.scopes = []
  frame.occurrences = []
  frame.branches = []
  frame.history = []
  frame.loops = []
  frame.phaseId = None
  frame.running = false
  frame.awaitingSync = false
  frame.timelineError = None
}

let start = (frame: transaction) => {
  clear(frame)
  frame.generation = frame.generation + 1
  frame.running = true
  frame.clocks->Array.push({id: "fight", originMs: frame.atMs, originBasis: Observed})
  let events = frame.document
  let owner = addScope(frame, ~id=fightScopeId(frame), ~clockId="fight", ~events=events.events, ())
  owner.phaseSyncs = Some(TimelinePlan.fightSyncs(frame.document))
}

let spend = budget => {
  budget.remaining = budget.remaining - 1
  if budget.remaining < 0 {
    JsError.throwWithMessage(
      "Timeline advance exceeds 10000 transitions; split the replay interval",
    )
  }
}

let skipCue = (frame: transaction, occurrence: occurrence, point: point) => {
  point.status = Skipped
  trace(frame, Skip, occurrence.definition.id)
  frame.diagnostics->Array.push({id: identity((occurrence.id, point.bindingId)), kind: SkippedCue})
}

let skipPast = (frame: transaction, scopeId) => {
  frame.occurrences->Array.forEach(occurrence => {
    if occurrence.scopeId == scopeId {
      occurrence.points->Array.forEach(point => {
        if (
          point.status == Pending &&
          dueTime(frame, occurrence) -. point.beforeMs < frame.atMs &&
          !activationPoint(
            frame,
            scope(frame, scopeId),
            occurrence.definition.atMs -. point.beforeMs,
          )
        ) {
          skipCue(frame, occurrence, point)
        }
      })
    }
  })
}

let phaseOwner = (frame: frame) =>
  frame.scopes->Array.find(owner => owner.parentId == Some(fightScopeId(frame)))

let activePhase = (frame: frame) =>
  frame.document.TimelinePlan.phases->Array.find(phase => Some(phase.id) == frame.phaseId)

let enter = (
  frame: transaction,
  phase: Definition.phase,
  ~resumeAtMs,
  ~joinedChoiceId=?,
  ~entrySyncs=[],
  ~originBasis=Observed,
  (),
) => {
  if Option.isSome(frame.phaseId) {
    phaseOwner(frame)->Option.forEach(owner => cancel(frame, owner.id))
  }
  frame.serial = frame.serial + 1
  let id = identity(("phase", phase.id, frame.serial))
  frame.phaseId = Some(phase.id)
  let startedAt = if originBasis == Scheduled {
    frame.atMs -. resumeAtMs
  } else {
    frame.atMs
  }
  traceAt(frame, Transition, phase.id, startedAt)
  frame.clocks->Array.push({id, originMs: frame.atMs -. resumeAtMs, originBasis})
  let owner = addScope(
    frame,
    ~id,
    ~clockId=id,
    ~parentId=fightScopeId(frame),
    ~events=phase.events,
    ~branches=phase.TimelineScopes.branches,
    ~loops=phase.TimelineScopes.loops,
    ~resumeAtMs,
    (),
  )
  joinedChoiceId->Option.forEach(choice => owner.joinedChoiceId = Some(choice))
  owner.entrySyncs = Some(entrySyncs)
  owner.phaseSyncs = Some(phase.syncs)
  if resumeAtMs > 0.0 {
    skipPast(frame, id)
  }
}

let rec advancePhase = (frame: transaction, budget) =>
  switch phaseDeadline(frame) {
  | Some(deadline) if deadline.dueMs <= frame.atMs =>
    spend(budget)
    // Sparse ticks enter at the logical deadline and retain the late half of the sync window.
    enter(
      frame,
      deadline.phase,
      ~resumeAtMs=frame.atMs -. deadline.dueMs,
      ~joinedChoiceId=?deadline.joinedChoiceId,
      ~entrySyncs=deadline.entrySyncs,
      ~originBasis=Scheduled,
      (),
    )
    advancePhase(frame, budget)
  | _ => ()
  }

let canResume = (frame: transaction) =>
  switch activePhase(frame) {
  | None => true
  | Some(phase) =>
    // A control-only waiting step has no scheduled work to interrupt.
    phase.events->Array.length == 0 &&
    phase.syncs->Array.length == 0 &&
    phase.TimelineScopes.sequences->Array.length == 0 &&
    phase.TimelineScopes.branches->Array.length == 0 &&
    phase.TimelineScopes.loops->Array.length == 0 &&
    !(frame.document->TimelinePlan.choices->Array.some(choice => choice.stepId == phase.id)) &&
    Option.isNone(scheduledPhase(frame.document, Some(phase.id)))
  }

type candidate = {phase: Definition.phase, resumeAtMs: float, joinedChoiceId: option<string>}

let isRecovery = (signal: Definition.signal) =>
  Option.isSome(signal.resumeAtMs) && Option.isNone(signal.from)

let phaseCandidates = (frame: transaction, observation, previous, ~recovery) => {
  let activeChoice =
    frame.document->TimelinePlan.choices->Array.find(choice => Some(choice.stepId) == frame.phaseId)
  let closedThrough =
    previous->Option.flatMap(owner => clock(frame, owner.clockId).elapsedBeforeCorrectionMs)
  frame.document.TimelinePlan.phases->Array.flatMap(phase => {
    let choiceOption =
      activeChoice->Option.mapOr(false, choice =>
        choice.options->Array.some(option => option.id == phase.id)
      )
    let matched = phase.enter->Array.filter(signal => {
      let selfEntry = signal.from == Some(phase.id) && Option.isSome(signal.atMs)
      isRecovery(signal) == recovery &&
      TimelineSignal.matches(signal, observation) &&
      (Some(phase.id) != frame.phaseId || selfEntry) &&
      (Option.isNone(signal.from) || signal.from == frame.phaseId) &&
      (!choiceOption ||
      closedThrough->Option.mapOr(
        true,
        closed => closed < TimelineTime.windowBounds(Definition.signalTiming(signal)).endMs,
      )) &&
      (Option.isNone(signal.atMs) ||
      previous->Option.mapOr(
        false,
        owner => TimelineTime.inWindow(Definition.signalTiming(signal), localTime(frame, owner)),
      ))
    })
    let offsets = matched->Array.map(signal => signal.resumeAtMs->Option.getOr(0.0))->Set.fromArray
    let joinedChoiceId =
      matched
      ->Array.find(signal => Option.isSome(signal.joinedChoiceId))
      ->Option.flatMap(signal => signal.joinedChoiceId)
    offsets
    ->Set.values
    ->Array.fromIterator
    ->Array.map((resumeAtMs): candidate => {phase, resumeAtMs, joinedChoiceId})
  })
}

type role =
  | @as("zone-exit") ZoneExit
  | @as("wipe") Wipe
  | @as("finish") Finish
  | @as("boss-complete") BossComplete
  | @as("start") Start
external roleKey: role => string = "%identity"
let roles = [ZoneExit, Wipe, Finish, BossComplete, Start]

let routePhase = (frame: transaction, observation, role, ~coldRecovery) => {
  let previous = phaseOwner(frame)
  let candidates = if coldRecovery {
    phaseCandidates(frame, observation, previous, ~recovery=true)
  } else {
    switch phaseCandidates(frame, observation, previous, ~recovery=false) {
    | [] if canResume(frame) => phaseCandidates(frame, observation, previous, ~recovery=true)
    | ordinary => ordinary
    }
  }
  switch candidates {
  | [candidate] =>
    enter(
      frame,
      candidate.phase,
      ~resumeAtMs=candidate.resumeAtMs,
      ~joinedChoiceId=?candidate.joinedChoiceId,
      (),
    )
    true
  | [] if role == Some(BossComplete) =>
    // Evaluate entry against the old phase before closing it.
    previous->Option.forEach(owner => cancel(frame, owner.id))
    frame.phaseId = None
    true
  | [] => Option.isSome(role)
  | _ =>
    frame.diagnostics->Array.push({id: "phase", kind: Ambiguous})
    true
  }
}

let control = (frame: transaction, observation: TimelineSignal.observation) => {
  let lifecycle = TimelinePlan.lifecycle(frame.document)
  if !frame.running && observation.kind == "InCombat" {
    frame.awaitingSync =
      observation.fields->Dict.get("inGameCombat") == Some("1") &&
        lifecycle
        ->Dict.get("start")
        ->Option.mapOr(false, signals =>
          signals->Array.some(signal =>
            signal.kind == "InCombat" && TimelineSignal.hasSelector(signal, "isGameEntering")
          )
        )
  }
  let alreadyRunning = frame.running
  let role = roles->Array.find(role =>
    lifecycle
    ->Dict.get(roleKey(role))
    ->Option.mapOr(false, signals =>
      signals->Array.some(
        signal =>
          (Option.isNone(signal.from) || signal.from == frame.phaseId) &&
            TimelineSignal.matches(signal, observation),
      )
    )
  )
  switch role {
  | Some(ZoneExit | Wipe | Finish) =>
    clear(frame)
    frame.diagnostics = []
    true
  | _ if Option.isSome(frame.timelineError) => true
  | _ =>
    let resumes =
      Option.isNone(role) &&
      !frame.running &&
      frame.document.TimelinePlan.phases->Array.some(phase =>
        phase.enter->Array.some(signal =>
          isRecovery(signal) && TimelineSignal.matches(signal, observation)
        )
      )
    if !frame.running && (role == Some(Start) || resumes) {
      start(frame)
    }
    if frame.running {
      let effective = role == Some(Start) && alreadyRunning ? None : role
      routePhase(frame, observation, effective, ~coldRecovery=resumes)
    } else {
      Option.isSome(role)
    }
  }
}
