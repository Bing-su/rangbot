open TimelineState

type previewRow = {id: string, remainingMs: float, active?: bool, progress?: float}

let upcomingPreview = (row: upcomingRow): previewRow =>
  if row.active {
    {id: row.eventId, remainingMs: row.remainingMs, active: true, progress: row.progress}
  } else {
    {id: row.eventId, remainingMs: row.remainingMs}
  }

type alternativeState =
  | @as("waiting") WaitingOption | @as("open") OpenOption | @as("unresolved") UnresolvedOption
type alternative = {
  scopeId: string,
  joinScopeId: option<string>,
  current: bool,
  choiceId: string,
  choiceAtMs: float,
  optionId: string,
  atMs: float,
  state: alternativeState,
  rows: array<upcomingRow>,
  omitted: int,
}
type truncation = | @as("budget") Budget | @as("maxRows") MaxRows
type forecast = {
  rows: array<upcomingRow>,
  alternatives: array<alternative>,
  truncated: bool,
  reason: option<truncation>,
}
type options = {horizonMs: float, maxRows: float}

type rankedRow = {sourceOffset: int, row: upcomingRow}
type candidate = {alternative: alternative, rows: array<rankedRow>}
type projection = {
  frame: frame,
  horizon: float,
  mutable budget: int,
  mutable limited: bool,
  rows: array<rankedRow>,
  alternatives: array<candidate>,
}

@val @scope("JSON") external scopeKey: 'a => string = "stringify"
@val @scope("Number") external infinity: float = "POSITIVE_INFINITY"
@val @scope("Number") external maxSafeInteger: float = "MAX_SAFE_INTEGER"

let compareRows = (left, right) => {
  if left.row.remainingMs == right.row.remainingMs {
    Int.compare(left.sourceOffset, right.sourceOffset)
  } else {
    Float.compare(left.row.remainingMs, right.row.remainingMs)
  }
}

let eventRoute = (event: TimelineScopes.event, relative) =>
  if relative {
    UnresolvedRoute
  } else if event.selected && !event.shared {
    Selected
  } else {
    Common
  }

let spend = result => {
  if result.budget == 0 {
    result.limited = true
    false
  } else {
    result.budget = result.budget - 1
    true
  }
}

let forCandidates = (result, items, visit) =>
  items
  ->Array.every(item => {
    if spend(result) {
      visit(item)
      true
    } else {
      false
    }
  })
  ->ignore

let append = (
  result,
  rows,
  originMs,
  endMs,
  scopeId,
  ~includeBoundary=false,
  ~previewPhaseScopeId=?,
  ~loop=?,
  ~relative=false,
  event: TimelineScopes.event,
) => {
  if spend(result) {
    let dueMs = originMs +. event.atMs
    let now = result.frame.atMs
    if (
      event.visible &&
      dueMs >= now &&
      dueMs <= result.horizon &&
      (dueMs < endMs || (dueMs == endMs && includeBoundary))
    ) {
      let row: upcomingRow = {
        active: false,
        durationMs: event.durationMs,
        eventId: event.id,
        occurrenceId: scopeKey((result.frame.generation, scopeId, event.id)),
        progress: 0.0,
        remainingMs: dueMs -. now,
        scopeId,
        originBasis: ScheduledOrigin,
        route: eventRoute(event, relative),
      }
      previewPhaseScopeId->Option.forEach(id => row.previewPhaseScopeId = Some(id))
      loop->Option.forEach(marker => row.loop = Some(marker))
      rows->Array.push({sourceOffset: event.sourceOffset, row})
    }
  }
}

let optionRows = (result, option: TimelineScopes.phase, atMs, deadline) => {
  let rows = []
  let next = scheduledPhase(result.frame.document, Some(option.id))
  let endMs = next->Option.mapOr(deadline, next => atMs +. next.afterMs)
  let scopeId = scopeKey((option.id, atMs))
  option.events->Array.forEach(event => {
    if !event.shared {
      append(
        result,
        rows,
        atMs,
        endMs,
        scopeId,
        ~includeBoundary=Option.isSome(next),
        ~relative=true,
        event,
      )
    }
  })
  rows->Array.sort(compareRows)
  rows
}

let previewScopeId = (id, originMs) => scopeKey(("preview", id, originMs))

let choiceSuccessor = (frame: frame, stepId, choiceId, deadline) =>
  // Repeated choices must match this execution even if the final candidate lands after the join.
  switch scheduledPhase(frame.document, Some(stepId)) {
  | Some(next) if next.joinedChoiceId == Some(choiceId) =>
    Some(previewScopeId(next.phase.id, deadline))
  | _ => None
  }

let selectionState = (windows: array<TimelineTime.bounds>, closedThroughMs, atMs) => {
  let remaining = windows->Array.filter(window => window.endMs > closedThroughMs)
  if remaining->Array.length == 0 {
    UnresolvedOption
  } else if remaining->Array.some(window => window.startMs <= atMs) {
    OpenOption
  } else {
    WaitingOption
  }
}

let choiceRows = (result, stepId, originMs, deadline, activeClock: option<clock>) => {
  let frame = result.frame
  let document = frame.document
  switch document->TimelinePlan.choices->Array.find(choice => choice.stepId == stepId) {
  | None => ()
  | Some(choice) =>
    let joinScopeId = choiceSuccessor(frame, stepId, choice.id, deadline)
    let correctedThrough = activeClock->Option.flatMap(clock => clock.elapsedBeforeCorrectionMs)
    let closedThroughMs = max(frame.atMs, originMs +. correctedThrough->Option.getOr(0.0))
    let phases = document->TimelinePlan.scopeDocument->TimelineScopes.phases
    forCandidates(result, choice.options, option => {
      let optionId = option.id
      let phase = phases->Array.find(phase => phase.id == optionId)
      let expectedAtMs =
        phase->Option.flatMap(phase =>
          phase.enter->Array.get(0)->Option.flatMap(signal => signal.atMs)
        )
      switch (phase, expectedAtMs) {
      | (Some(phase), Some(expectedAtMs)) =>
        let atMs = originMs +. expectedAtMs
        let windows =
          phase.enter->Array.map(signal =>
            TimelineTime.windowBoundsAt(TimelineScopes.signalTiming(signal), Some(atMs))
          )
        if atMs <= result.horizon && windows->Array.some(window => window.startMs < deadline) {
          let alternative: alternative = {
            scopeId: previewScopeId(stepId, originMs),
            joinScopeId,
            current: Option.isSome(activeClock),
            choiceId: choice.id,
            choiceAtMs: originMs +. choice.atMs,
            optionId,
            atMs,
            state: selectionState(windows, closedThroughMs, frame.atMs),
            rows: [],
            omitted: 0,
          }
          let rows = optionRows(result, phase, atMs, deadline)
          result.alternatives->Array.push({alternative, rows})
        }
      | _ => JsError.throwWithMessage("Missing choice option time: " ++ optionId)
      }
    })
  }
}

let loopRows = (
  result,
  definition: TimelineScopes.loop,
  originMs,
  loop: iteration,
  endMs,
  previewPhaseScopeId,
) => {
  let first = loop.scheduled ? 0 : loop.iteration + 1
  let rec iterations = (current, origin) => {
    let available = definition.count->Option.mapOr(true, count => current < count)
    if origin <= result.horizon && origin < endMs && available && spend(result) {
      let scopeId = scopeKey((loop.id, current))
      definition.loopEvents->Array.forEach(event =>
        append(result, result.rows, origin, endMs, scopeId, ~previewPhaseScopeId?, ~loop, event)
      )
      iterations(current + 1, origin +. definition.everyMs)
    }
  }
  iterations(first, originMs)
}

let currentRows = (result, deadline, closingStepScopeId) => {
  let frame = result.frame
  forCandidates(result, frame.occurrences, occurrence => {
    let event = occurrence.definition
    let owner = scope(frame, occurrence.scopeId)
    let dueMs = dueTime(frame, occurrence)
    let remainingMs = dueMs -. frame.atMs
    let active = remainingMs <= 0.0 && event.durationMs > 0.0
    // A correction can make a consumed delivery useful as a future row again.
    let eligible =
      occurrence.points->Array.some(point =>
        Option.isNone(point.bindingId) && (point.status == Pending || point.status == Emitted)
      )
    let withinScope =
      Option.isNone(owner.parentId) ||
      dueMs < deadline ||
      (dueMs == deadline && Some(owner.id) == closingStepScopeId)
    let visible = event.visible && eligible && dueMs <= result.horizon && withinScope
    if (
      visible &&
      (remainingMs >= 0.0 || active) &&
      (!active || remainingMs +. event.durationMs > 0.0)
    ) {
      let originBasis = switch clock(frame, owner.clockId).originBasis {
      | Observed => ObservedOrigin
      | Scheduled => ScheduledOrigin
      }
      let row: upcomingRow = {
        active,
        durationMs: event.durationMs,
        eventId: event.id,
        occurrenceId: occurrence.id,
        progress: active ? -.remainingMs /. event.durationMs : 0.0,
        remainingMs: active ? remainingMs +. event.durationMs : remainingMs,
        scopeId: owner.id,
        originBasis,
        route: eventRoute(event, false),
      }
      result.rows->Array.push({sourceOffset: event.sourceOffset, row})
    }
  })
}

type readOnlyLoop = loopExecution

let loopMarker = (execution: readOnlyLoop): iteration => {
  id: execution.id,
  iteration: execution.iteration,
  total: execution.definition.count,
  scheduled: execution.status != Running || Option.isNone(execution.bodyId),
}

let activeLoops = (result, deadline) => {
  let frame = result.frame
  forCandidates(result, frame.loops, execution => {
    if execution.status == Waiting || execution.status == Running {
      let parent = scope(frame, execution.scopeId)
      let marker = loopMarker(execution)
      let definition = execution.definition
      let first = switch execution.bodyId {
      | Some(bodyId) if !marker.scheduled => clock(frame, bodyId).originMs +. definition.everyMs
      | _ => clock(frame, parent.clockId).originMs +. parent.offsetMs +. definition.startMs
      }
      loopRows(result, definition, first, marker, deadline, None)
    }
  })
}

let rec scheduledRows = (result, scheduled: option<scheduledPhase>, origin) =>
  switch scheduled {
  | Some(next) if origin <= result.horizon && spend(result) =>
    let phase = next.phase
    let next = scheduledPhase(result.frame.document, Some(phase.id))
    let endMs = next->Option.mapOr(infinity, next => origin +. next.afterMs)
    let scopeId = previewScopeId(phase.id, origin)
    choiceRows(result, phase.id, origin, endMs, None)
    phase.events->Array.forEach(event =>
      append(result, result.rows, origin, endMs, scopeId, ~includeBoundary=true, event)
    )
    phase
    ->TimelineScopes.loops
    ->Array.forEach(loop =>
      loopRows(
        result,
        loop,
        origin +. loop.startMs,
        {
          id: scopeId ++ "/" ++ loop.loopId,
          iteration: 0,
          total: loop.count,
          scheduled: true,
        },
        endMs,
        Some(scopeId),
      )
    )
    scheduledRows(result, next, endMs)
  | _ => ()
  }

let rec distributeRows = (pending: array<candidate>, index, remaining) => {
  if remaining > 0.0 && pending->Array.length > 0 {
    let pending = pending->Array.filter(candidate => index < candidate.rows->Array.length)
    let remaining = pending->Array.reduce(remaining, (remaining, candidate: candidate) => {
      switch candidate.rows->Array.get(index) {
      | Some(ranked) if remaining > 0.0 =>
        candidate.alternative.rows->Array.push(ranked.row)
        remaining -. 1.0
      | _ => remaining
      }
    })
    distributeRows(pending, index + 1, remaining)
  }
}

let finish = (result, maxRows) => {
  // Keep each option represented as long as the row limit allows.
  distributeRows(result.alternatives, 0, maxRows)
  let alternatives = result.alternatives->Array.map(candidate => {
    let alternative = candidate.alternative
    {...alternative, omitted: candidate.rows->Array.length - alternative.rows->Array.length}
  })
  let limit = min(maxRows, result.rows->Array.length->Int.toFloat)->Float.toInt
  let reason = if result.limited {
    Some(Budget)
  } else if (
    result.rows->Array.length > limit ||
      alternatives->Array.some(alternative => alternative.omitted > 0)
  ) {
    Some(MaxRows)
  } else {
    None
  }
  // Only the projection is sorted. Execution state stays immutable.
  result.rows->Array.sort(compareRows)
  {
    rows: result.rows->Array.slice(~start=0, ~end=limit)->Array.map(candidate => candidate.row),
    alternatives,
    truncated: Option.isSome(reason),
    reason,
  }
}

let project = (frame: frame, options) => {
  let result = {
    frame,
    rows: [],
    budget: 10_000,
    limited: false,
    horizon: frame.atMs +. options.horizonMs,
    alternatives: [],
  }
  if result.horizon > maxSafeInteger {
    JsError.RangeError.throwWithMessage("Projection horizon exceeds the safe time range")
  }
  if Option.isNone(frame.timelineError) {
    let {phase: activeOwner} = activeScopes(frame)
    let next = scheduledPhase(frame.document, frame.phaseId)
    let deadline = switch (next, activeOwner) {
    | (Some(next), Some(owner)) => clock(frame, owner.clockId).originMs +. next.afterMs
    | _ => infinity
    }
    // The outgoing step can preview its last attack at the transition deadline.
    currentRows(result, deadline, activeOwner->Option.map(owner => owner.id))
    switch (activeOwner, frame.phaseId) {
    | (Some(owner), Some(phaseId)) =>
      let current = clock(frame, owner.clockId)
      choiceRows(result, phaseId, current.originMs, deadline, Some(current))
    | _ => ()
    }
    activeLoops(result, deadline)
    scheduledRows(result, next, deadline)
  }
  finish(result, options.maxRows)
}

let forDisplay = frame => project(frame, {horizonMs: 3_600_000.0, maxRows: 10_000.0})
