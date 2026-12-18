open TimelineState

type delivery = {occurrence: occurrence, point: point, eventDueMs: float}

@val @scope("Math") external minimum: (float, float) => float = "min"
@val @scope("Number") external infinity: float = "POSITIVE_INFINITY"

let deliver = (frame: transaction) => {
  // Sort a fresh list so sparse replay ticks keep cues in chronological order.
  let ordered = frame.occurrences->Array.flatMap(occurrence => {
    if occurrence.points->Array.length == 0 {
      []
    } else {
      let eventDueMs = dueTime(frame, occurrence)
      occurrence.points->Array.map(point => {occurrence, point, eventDueMs})
    }
  })
  ordered->Array.sort((left, right) => {
    let delta = left.eventDueMs -. left.point.beforeMs -. right.eventDueMs +. right.point.beforeMs
    if delta == 0.0 || Float.isNaN(delta) {
      Int.compare(left.occurrence.definition.sourceOffset, right.occurrence.definition.sourceOffset)
    } else {
      Float.compare(delta, 0.0)
    }
  })
  ordered->Array.forEach(({occurrence, point, eventDueMs}: delivery) => {
    let owner = scope(frame, occurrence.scopeId)
    let dueMs = eventDueMs -. point.beforeMs
    let activatedZero = activationPoint(frame, owner, occurrence.definition.atMs -. point.beforeMs)
    if point.status == Pending && (dueMs <= frame.atMs || activatedZero) {
      point.status = Emitted
      frame.cues->Array.push({
        atMs: frame.atMs,
        beforeMs: point.beforeMs,
        bindingId: point.bindingId,
        dueMs,
        eventDueMs,
        eventId: occurrence.definition.id,
        occurrenceId: occurrence.id,
        scopeId: owner.id,
      })
    }
  })
}

let nextDeadline = (frame: frame) => {
  let nextCue = frame.occurrences->Array.reduce(infinity, (next, occurrence) =>
    occurrence.points->Array.reduce(next, (next, point) =>
      if point.status == Pending {
        minimum(next, dueTime(frame, occurrence) -. point.beforeMs)
      } else {
        next
      }
    )
  )
  let nextPhase =
    phaseDeadline(frame)->Option.mapOr(nextCue, phase => minimum(nextCue, phase.dueMs))
  frame.loops->Array.reduce(nextPhase, (next, execution) =>
    switch (execution.status, execution.bodyId) {
    | (Waiting, _) =>
      let owner = scope(frame, execution.scopeId)
      minimum(
        next,
        clock(frame, owner.clockId).originMs +. owner.offsetMs +. execution.definition.startMs,
      )
    | (Running, Some(bodyId)) =>
      minimum(next, clock(frame, bodyId).originMs +. execution.definition.everyMs)
    | _ => next
    }
  )
}
