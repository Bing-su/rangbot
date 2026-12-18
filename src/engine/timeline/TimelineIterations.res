open TimelineState
module Definition = TimelineScopes

let isActive = (execution: loopExecution) =>
  execution.status == Waiting || execution.status == Running

let nominalStart = (frame: frame, execution: loopExecution) => {
  let owner = scope(frame, execution.scopeId)
  clock(frame, owner.clockId).originMs +. owner.offsetMs +. execution.definition.startMs
}

let beginIteration = (frame: transaction, execution: loopExecution, originMs, originBasis) => {
  let definition = execution.definition
  TimelineLifecycle.traceAt(frame, Transition, definition.loopId, originMs)
  let id = TimelineLifecycle.identity((execution.id, execution.iteration))
  execution.bodyId = Some(id)
  execution.status = Running
  frame.clocks->Array.push({id, originMs, originBasis})
  let owner = TimelineLifecycle.addScope(
    frame,
    ~id,
    ~clockId=id,
    ~parentId=execution.scopeId,
    ~events=definition.loopEvents,
    ~branches=Definition.loopBranches(definition),
    (),
  )
  owner.phaseSyncs = Some(definition.loopSyncs)
  TimelineLifecycle.skipPast(frame, id)
  TimelineBranches.update(frame)
}

let matchesEarlyStart = (frame: transaction, execution: loopExecution, observation) => {
  let {definition, bodyId} = execution
  if (
    execution.openingSyncs->Array.length == 0 ||
    !isActive(execution) ||
    (Option.isSome(bodyId) && Some(execution.iteration + 1) == definition.count)
  ) {
    false
  } else {
    // Check the parent reference even when this iteration already has its own clock.
    let owner = scope(frame, execution.scopeId)
    let origin = switch bodyId {
    | Some(id) => clock(frame, id).originMs +. definition.everyMs
    | None => clock(frame, owner.clockId).originMs +. owner.offsetMs +. definition.startMs
    }
    let relativeMs = frame.atMs -. origin
    relativeMs < 0.0 &&
      execution.openingSyncs->Array.some(signal =>
        TimelineTime.inWindow(Definition.signalTiming(signal), relativeMs) &&
        TimelineSignal.matches(signal, observation)
      )
  }
}

let startEarly = (frame: transaction, observation, budget) => {
  if frame.loops->Array.length > 0 {
    let active = switch frame.loops->Array.find(loop => loop.status == Running) {
    | Some(loop) => [loop]
    | None => frame.loops
    }
    switch active->Array.filter(loop => matchesEarlyStart(frame, loop, observation)) {
    | [] => ()
    | [loop] =>
      TimelineLifecycle.spend(budget)
      loop.bodyId->Option.forEach(bodyId => {
        TimelineLifecycle.cancel(frame, bodyId)
        loop.iteration = loop.iteration + 1
      })
      beginIteration(frame, loop, frame.atMs, Observed)
    | _ => frame.diagnostics->Array.push({id: "sync", kind: Ambiguous})
    }
  }
}

let rec advance = (frame: transaction, execution: loopExecution, budget) =>
  switch (execution.status, execution.bodyId) {
  | (Running, Some(bodyId)) =>
    let nextOriginMs = clock(frame, bodyId).originMs +. execution.definition.everyMs
    if frame.atMs >= nextOriginMs {
      TimelineLifecycle.spend(budget)
      TimelineLifecycle.cancel(frame, bodyId)
      execution.iteration = execution.iteration + 1
      if Some(execution.iteration) == execution.definition.count {
        execution.status = Exited
        execution.bodyId = None
      } else {
        beginIteration(frame, execution, nextOriginMs, Scheduled)
        advance(frame, execution, budget)
      }
    }
  | _ => ()
  }

let prepare = (frame: transaction, budget, activateNewScopes) => {
  // A forward correction can cross several starts. Settle an active body first.
  let ordered = frame.loops->Array.filter(isActive)
  ordered->Array.sort((left, right) => {
    let leftRunning = left.status == Running
    let rightRunning = right.status == Running
    if leftRunning != rightRunning {
      Int.compare(rightRunning ? 1 : 0, leftRunning ? 1 : 0)
    } else {
      let leftStart = nominalStart(frame, left)
      let rightStart = nominalStart(frame, right)
      if leftStart == rightStart {
        Int.compare(left.definition.sourceOffset, right.definition.sourceOffset)
      } else {
        Float.compare(leftStart, rightStart)
      }
    }
  })
  ordered->Array.forEach(execution => {
    let definition = execution.definition
    let owner = scope(frame, execution.scopeId)
    let localMs = localTime(frame, owner) -. owner.offsetMs
    if (
      !execution.missedExit &&
      definition.until->Array.length > 0 &&
      definition.until->Array.every(signal =>
        Option.isSome(signal.atMs) &&
        Option.isSome(signal.afterMs) &&
        localMs >= TimelineTime.windowBounds(Definition.signalTiming(signal)).endMs
      )
    ) {
      execution.missedExit = true
      frame.diagnostics->Array.push({id: execution.id, kind: Unresolved})
    }
    if (
      execution.status == Waiting &&
      (activateNewScopes || owner.activatedAtMs < frame.atMs) &&
      localMs >= definition.startMs
    ) {
      TimelineLifecycle.spend(budget)
      if frame.loops->Array.some(other => other.status == Running) {
        execution.status = Blocked
        frame.diagnostics->Array.push({id: execution.id, kind: Violation})
      } else {
        beginIteration(frame, execution, nominalStart(frame, execution), Scheduled)
      }
    }
    advance(frame, execution, budget)
  })
}

let acceptsExit = (frame: transaction, observation, execution: loopExecution) => {
  if !isActive(execution) {
    false
  } else {
    let definition = execution.definition
    switch execution.bodyId {
    | Some(bodyId)
      if Some(execution.iteration + 1) == definition.count &&
        frame.atMs >= clock(frame, bodyId).originMs +. definition.everyMs => false
    | _ =>
      let owner = scope(frame, execution.scopeId)
      let localMs = localTime(frame, owner) -. owner.offsetMs
      definition.until->Array.some(signal =>
        TimelineSignal.matches(signal, observation) &&
        TimelineTime.inWindow(Definition.signalTiming(signal), localMs)
      )
    }
  }
}

let acceptExit = (frame: transaction, observation) => {
  switch frame.loops->Array.filter(acceptsExit(frame, observation, _)) {
  | [] => false
  | [execution] if !TimelineBranches.hasAction(frame, observation) =>
    execution.bodyId->Option.forEach(id => TimelineLifecycle.cancel(frame, id))
    execution.status = Exited
    execution.bodyId = None
    true
  | _ =>
    frame.diagnostics->Array.push({id: "loop-exit", kind: Ambiguous})
    true
  }
}
