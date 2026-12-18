open TimelineScopes

type declaration = {events: array<event>, phases: array<phase>, lifecycle: dict<array<signal>>}
external scopeDocument: declaration => document = "%identity"
@get external branchId: branch => string = "id"
@val @scope("Number") external infinity: float = "POSITIVE_INFINITY"
@val @scope("Math") external minimum: (float, float) => float = "min"
@val @scope("Math") external maximum: (float, float) => float = "max"

let ensure = (condition, message) => {
  if !condition {
    JsError.throwWithMessage(message)
  }
}

type selection = (string, string)
@val @scope("JSON") external selectionKey: selection => string = "stringify"

let optionsOverlap = (left, right, branch) => {
  let first = TimelineTime.windowBounds(signalTiming(left))
  let second = TimelineTime.windowBounds(signalTiming(right))
  let openMs = branch->Option.mapOr(0.0, opensAt)
  let closeMs = branch->Option.mapOr(infinity, closesAt)
  maximum(openMs, maximum(first.startMs, second.startMs)) <
  minimum(closeMs, minimum(first.endMs, second.endMs)) && TimelineSignal.literalOverlap(left, right)
}

let samePrerequisites = (left, right) => {
  let leftRequires = left.requires->Array.map(selectionKey)->Set.fromArray
  let rightRequires = right.requires->Array.map(selectionKey)->Set.fromArray
  leftRequires->Set.size == rightRequires->Set.size &&
    leftRequires->Set.values->Array.fromIterator->Array.every(key => rightRequires->Set.has(key))
}

let checkOptionCollisions = branch => {
  let options = options(branch)
  options->Array.forEachWithIndex((left, index) => {
    left.conditions->Array.forEachWithIndex((entry, entryIndex) => {
      let overlaps =
        left.conditions
        ->Array.slice(~start=entryIndex + 1)
        ->Array.some(
          other =>
            entry.resumeAtMs != other.resumeAtMs && optionsOverlap(entry, other, Some(branch)),
        )
      ensure(!overlaps, "Conflicting entry offsets for option " ++ left.id)
    })
    options
    ->Array.slice(~start=index + 1)
    ->Array.forEach(right => {
      // Equally gated options need distinct discriminators even outside the branch window.
      if samePrerequisites(left, right) {
        let overlaps =
          left.conditions->Array.some(
            leftSignal =>
              right.conditions->Array.some(
                rightSignal => optionsOverlap(leftSignal, rightSignal, None),
              ),
          )
        ensure(
          !overlaps,
          "Conflicting options in " ++ branchId(branch) ++ ": " ++ left.id ++ "/" ++ right.id,
        )
      }
    })
  })
}

let checkPhaseReentry = (phase, lateSyncs) => {
  let repeats = phase.enter->Array.filter(entry => entry.from == Some(phase.id))
  repeats->Array.forEach(entry =>
    ensure(
      entry.atMs->Option.mapOr(false, atMs => atMs > entry.beforeMs),
      "Self entry requires a window strictly after the new execution origin",
    )
  )
  phase.enter->Array.forEach(entry =>
    entry.resumeAtMs->Option.forEach(checkpoint => {
      let overlaps =
        repeats->Array.some(
          next =>
            Option.isSome(next.atMs) &&
            TimelineTime.inWindow(signalTiming(next), checkpoint) &&
            TimelineSignal.signalsMayOverlap(entry, next),
        )
      ensure(!overlaps, "Entry checkpoint overlaps a matching reentry window")
    })
  )
  lateSyncs->Array.forEach(anchor => {
    let firstOpening = repeats->Array.reduce(infinity, (opening, entry) =>
      if TimelineSignal.signalsMayOverlap(anchor, entry) {
        minimum(opening, entry.atMs->Option.getOr(0.0) -. entry.beforeMs)
      } else {
        opening
      }
    )
    ensure(
      anchor.afterMs->Option.mapOr(false, afterMs => afterMs <= firstOpening),
      "Late self entry correction overlaps the next execution entry window",
    )
  })
}

type zeroTiming = {atMs: float, beforeMs: float}
@val @scope("Object") external withTiming: (dict<unit>, signal, zeroTiming) => signal = "assign"
@val @scope("Object")
external fromEntries: Iterator.t<(string, TimelineState.timedEntry)> => dict<
  TimelineState.timedEntry,
> = "fromEntries"

let compileTimedPhases = (phases, ids) => {
  let transitions = Map.make()
  phases->Array.forEachWithIndex((phase, phaseIndex) => {
    phase.after->Array.forEach(transition => {
      ensure(ids->Set.has(transition.from), "Unknown phase: " ++ transition.from)
      ensure(
        !(transitions->Map.has(transition.from)),
        "Duplicate timed transition from phase: " ++ transition.from,
      )
      let entrySyncs =
        phase.enter
        ->Array.filter(
          entry =>
            entry.from == Some(transition.from) &&
            entry.atMs == Some(transition.atMs) &&
            entry.resumeAtMs->Option.getOr(0.0) == 0.0,
        )
        ->Array.map(entry => withTiming(Dict.make(), entry, {atMs: 0.0, beforeMs: 0.0}))
      let scheduled: TimelineState.timedEntry = {
        joinedChoiceId: transition.joinedChoiceId,
        phaseIndex,
        afterMs: transition.atMs,
        entrySyncs,
      }
      transitions->Map.set(transition.from, scheduled)
    })
    let lateSyncs = switch transitions->Map.get(phase.id) {
    | Some(timer) if timer.phaseIndex == phaseIndex => timer.entrySyncs
    | _ => []
    }
    checkPhaseReentry(phase, lateSyncs)
  })
  transitions->Map.entries->fromEntries
}

let checkBounds = (id, atMs, latestMs, everyMs, includeBoundary) => {
  let valid = atMs->Option.mapOr(false, offset => {
    let latest = latestMs +. offset
    includeBoundary ? latest <= everyMs : latest < everyMs
  })
  ensure(valid, id ++ " crosses the iteration boundary")
}

let checkSyncs = (syncs: array<timedSignal>, latestMs, everyMs, includeBoundary) => {
  everyMs->Option.forEach(everyMs =>
    syncs->Array.forEach(sync =>
      checkBounds("Sync", sync.signal.atMs, latestMs, everyMs, includeBoundary)
    )
  )
}

let mergeEnd = (body: merge, loop) =>
  switch loop {
  | None => 0.0
  | Some(_) =>
    body.conditions->Array.reduce(0.0, (latest, condition) => {
      ensure(
        Option.isSome(condition.atMs) && Option.isSome(condition.afterMs),
        "Loop merge requires a finite window",
      )
      maximum(latest, TimelineTime.windowBounds(signalTiming(condition)).endMs)
    })
  }

let checkPhaseReference = (ids, signal: signal) =>
  signal.from->Option.forEach(from => ensure(ids->Set.has(from), "Unknown phase: " ++ from))

let validateRequirements = branches => {
  let complete = Set.make()
  let visiting = Set.make()
  // All IDs are registered before this walk, so forward references are available.
  let rec visit = id => {
    ensure(!(visiting->Set.has(id)), "Cyclic requires: " ++ id)
    if !(complete->Set.has(id)) {
      let item = switch branches->Map.get(id) {
      | Some(item) => item
      | None => JsError.throwWithMessage("Unknown branch: " ++ id)
      }
      visiting->Set.add(id)
      item
      ->options
      ->Array.forEach(option => {
        let required = Map.make()
        option.requires->Array.forEach(((branchId, optionId)) => {
          ensure(branchId != id, "An option cannot require its own branch")
          let supported =
            branches
            ->Map.get(branchId)
            ->Option.mapOr(
              false,
              branch => branch->options->Array.some(candidate => candidate.id == optionId),
            )
          ensure(supported, "Unknown requires: " ++ branchId ++ "/" ++ optionId)
          ensure(
            required->Map.get(branchId)->Option.mapOr(true, old => old == optionId),
            "Contradictory requires",
          )
          required->Map.set(branchId, optionId)
          visit(branchId)
        })
      })
      visiting->Set.delete(id)->ignore
      complete->Set.add(id)
    }
  }
  branches->Map.keys->Array.fromIterator->Array.forEach(visit)
}

let validate = (document: declaration) => {
  let sharedEvents = Map.make()
  let ids = Map.make()
  let branches = Map.make()
  let phaseIds = document.phases->Array.map(phase => phase.id)->Set.fromArray
  let unique = (kind, value) => {
    let seen = switch ids->Map.get(kind) {
    | Some(seen) => seen
    | None =>
      let seen = Set.make()
      ids->Map.set(kind, seen)
      seen
    }
    ensure(!(seen->Set.has(value)), "Duplicate " ++ kind ++ " ID: " ++ value)
    seen->Set.add(value)
  }
  let checkEvents = (items: array<event>, latestMs, everyMs, includeBoundary) => {
    items->Array.forEach(item => {
      if !(item.shared && sharedEvents->Map.get(item.id) == Some(item.sourceOffset)) {
        unique("event", item.id)
        if item.shared {
          sharedEvents->Map.set(item.id, item.sourceOffset)
        }
        everyMs->Option.forEach(everyMs => {
          checkBounds("Event " ++ item.id, Some(item.atMs), latestMs, everyMs, includeBoundary)
          item.syncs->Array.forEach(
            sync =>
              checkBounds("Sync in " ++ item.id, sync.atMs, latestMs, everyMs, includeBoundary),
          )
        })
      }
    })
  }
  document.lifecycle
  ->Dict.get("boss-complete")
  ->Option.forEach(signals => signals->Array.forEach(checkPhaseReference(phaseIds, _)))
  let schedule = compileTimedPhases(document.phases, phaseIds)
  document
  ->scopeDocument
  ->timelineScopes
  ->Array.forEach(scope =>
    switch scope {
    | Fight({body}) => checkEvents(body.events, 0.0, None, false)
    | Sequence({body}) => checkEvents(body.events, 0.0, None, false)
    | Phase({body}) =>
      unique("phase", body.id)
      body.enter->Array.forEach(checkPhaseReference(phaseIds, _))
      checkEvents(body.events, 0.0, None, false)
    | Branch({body, loop}) =>
      let id = branchId(body)
      unique("branch", id)
      branches->Map.set(id, body)
      checkOptionCollisions(body)
      let insideLoop = loop->Option.mapOr(true, iteration => closesAt(body) <= iteration.everyMs)
      ensure(insideLoop, "Branch " ++ id ++ " crosses the iteration boundary")
    | Option({body, branch, loop}) =>
      let latestMs = closesAt(branch)
      let everyMs = loop->Option.map(iteration => iteration.everyMs)
      // Selection can approach the close at input precision.
      checkEvents(body.events, latestMs, everyMs, true)
      checkSyncs(body.syncs, latestMs, everyMs, true)
      ensure(
        Option.isNone(loop) || body->optionLoops->Array.length == 0,
        "Nested loops are unsupported",
      )
    | Merge({body, loop}) =>
      let latestMs = mergeEnd(body, loop)
      let everyMs = loop->Option.map(iteration => iteration.everyMs)
      checkEvents(body.events, latestMs, everyMs, true)
      checkSyncs(body.syncs, latestMs, everyMs, true)
    | Loop({body}) =>
      unique("loop", body.loopId)
      checkEvents(body.loopEvents, 0.0, Some(body.everyMs), false)
      checkSyncs(body.loopSyncs, 0.0, Some(body.everyMs), false)
    }
  )
  validateRequirements(branches)
  schedule
}
