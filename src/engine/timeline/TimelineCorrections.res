open TimelineState
module Definition = TimelineScopes

let startSequences = (frame: transaction, observation) => {
  let started = Set.make()
  switch (TimelineLifecycle.activePhase(frame), TimelineLifecycle.phaseOwner(frame)) {
  | (Some(phase), Some(parent)) =>
    phase
    ->Definition.sequences
    ->Array.filter(sequence =>
      sequence.on->Array.some(signal => TimelineSignal.matches(signal, observation))
    )
    ->Array.forEach(sequence => {
      frame.scopes
      ->Array.find(owner =>
        owner.parentId == Some(parent.id) && owner.sequenceId == Some(sequence.id)
      )
      ->Option.forEach(owner => TimelineLifecycle.cancel(frame, owner.id))
      frame.serial = frame.serial + 1
      let id = TimelineLifecycle.identity(("sequence", sequence.id, frame.serial))
      TimelineLifecycle.trace(frame, Transition, sequence.id)
      // The sequence owns its clock across restarts and corrections.
      frame.clocks->Array.push({id, originMs: frame.atMs, originBasis: Observed})
      let owner = TimelineLifecycle.addScope(
        frame,
        ~id,
        ~clockId=id,
        ~parentId=parent.id,
        ~events=sequence.events,
        (),
      )
      owner.sequenceId = Some(sequence.id)
      owner.phaseSyncs = Some(sequence.syncs->Array.copy)
      started->Set.add(id)
    })
  | _ => ()
  }
  started
}

type source = {
  definitionId: string,
  scopeId: string,
  sourceOffset: int,
  syncs: array<Definition.signal>,
}

let syncSources = (frame: transaction) => {
  let phaseId = frame.phaseId->Option.getOr("fight")
  let scopes = frame.scopes->Array.flatMap(owner => {
    let definitionId = owner.sequenceId->Option.getOr(phaseId)
    owner.phaseSyncs
    ->Option.getOr([])
    ->Array.map(sync => {
      {definitionId, scopeId: owner.id, sourceOffset: sync.sourceOffset, syncs: [sync.signal]}
    })
  })
  let occurrences = frame.occurrences->Array.map(occurrence => {
    let definition = occurrence.definition
    {
      definitionId: definition.id,
      scopeId: occurrence.scopeId,
      sourceOffset: definition.sourceOffset,
      syncs: definition.syncs,
    }
  })
  let entries = frame.scopes->Array.filterMap(owner =>
    owner.entrySyncs->Option.map(syncs => {
      definitionId: phaseId,
      scopeId: owner.id,
      sourceOffset: 0,
      syncs,
    })
  )
  Array.flat([scopes, occurrences, entries])
}

let syncDestinations = (frame: transaction, observation, started) => {
  let destinations: array<TimelineSync.destination> = []
  // Completed rows remain visible for their duration but stop listening to sequence syncs.
  let pending =
    frame.occurrences
    ->Array.filter(occurrence => occurrence.points->Array.some(point => point.status == Pending))
    ->Array.map(occurrence => occurrence.scopeId)
    ->Set.fromArray
  syncSources(frame)->Array.forEach(source => {
    let owner = scope(frame, source.scopeId)
    let eligible =
      Option.isNone(owner.sequenceId) ||
      (!(started->Set.has(owner.id)) && pending->Set.has(owner.id))
    if eligible {
      source.syncs->Array.forEachWithIndex((signal, signalOrder) =>
        switch signal.atMs {
        | Some(atMs) if TimelineSignal.matches(signal, observation) =>
          let timing = Definition.signalTiming(signal)
          if TimelineTime.inWindow(timing, localTime(frame, owner) -. owner.offsetMs) {
            destinations->Array.push({
              definitionId: source.definitionId,
              clockId: owner.clockId,
              originMs: frame.atMs -. owner.offsetMs -. atMs,
              endMs: clock(frame, owner.clockId).originMs +.
              owner.offsetMs +.
              TimelineTime.windowBounds(timing).endMs,
              sourceOffset: Int.toFloat(source.sourceOffset),
              signalOrder,
            })
          }
        | _ => ()
        }
      )
    }
  })
  destinations
}

// Entry anchors disappear from the runtime snapshot when consumed.
external scopeFields: scope => dict<array<Definition.signal>> = "%identity"

let consumeEntrySyncs = (frame: transaction, clockId, observation, clockMoved) => {
  frame.scopes->Array.forEach(owner => {
    if owner.clockId == clockId {
      owner.entrySyncs->Option.forEach(syncs => {
        let consumed =
          clockMoved ||
          syncs->Array.some(
            signal => {
              let localMs = localTime(frame, owner) -. owner.offsetMs
              // An anchor contributes to a no-op only at the exact target time.
              signal.atMs == Some(localMs) &&
              TimelineTime.inWindow(Definition.signalTiming(signal), localMs) &&
              TimelineSignal.matches(signal, observation)
            },
          )
        if consumed {
          owner->scopeFields->Dict.delete("entrySyncs")
        }
      })
    }
  })
}

let skipCrossedCues = (frame: transaction, clockId, beforeMs, afterMs) => {
  frame.occurrences->Array.forEach(occurrence => {
    let owner = scope(frame, occurrence.scopeId)
    if owner.clockId == clockId {
      occurrence.points->Array.forEach(point => {
        let dueMs = owner.offsetMs +. occurrence.definition.atMs -. point.beforeMs
        if point.status == Pending && dueMs >= beforeMs && dueMs < afterMs {
          TimelineLifecycle.skipCue(frame, occurrence, point)
        }
      })
    }
  })
}

let synchronize = (frame: transaction, observation, started) => {
  switch TimelineSync.select(syncDestinations(frame, observation, started)) {
  | ClockConflict =>
    frame.diagnostics->Array.push({id: "sync", kind: Ambiguous})
    true
  | NoMatch => false
  | Correct({destination}) =>
    let current = switch frame.clocks->Array.find(item => item.id == destination.clockId) {
    | Some(current) => current
    | None => JsError.throwWithMessage("Missing synchronization clock")
    }
    let beforeMs = frame.atMs -. current.originMs
    let afterMs = frame.atMs -. destination.originMs
    if frame.traceEnabled {
      frame.trace->Array.push({
        kind: Sync,
        id: destination.definitionId,
        atMs: frame.atMs,
        inputSequence: frame.inputSequence,
        previousOriginMs: current.originMs,
        originMs: destination.originMs,
      })
    }
    consumeEntrySyncs(frame, current.id, observation, beforeMs != afterMs)
    if afterMs < beforeMs {
      // A correction can move the clock but cannot undo a choice window's expiry.
      current.elapsedBeforeCorrectionMs = Some(
        max(current.elapsedBeforeCorrectionMs->Option.getOr(0.0), beforeMs),
      )
    }
    current.originMs = destination.originMs
    current.originBasis = Observed
    skipCrossedCues(frame, current.id, beforeMs, afterMs)
    true
  }
}
