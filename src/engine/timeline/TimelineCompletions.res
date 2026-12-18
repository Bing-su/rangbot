open TimelineState

type recent = {
  id: string,
  eventId: string,
  name: string,
  audience: TimelineScopes.audience,
  age: float,
}

let historyMs = 2000.0

let emittedWithoutBinding = (point: point) =>
  point.beforeMs == 0.0 && Option.isNone(point.bindingId) && point.status == Emitted

let completion = (frame: frame, occurrence: occurrence) => {
  let event = occurrence.definition
  if !event.visible || !(occurrence.points->Array.some(emittedWithoutBinding)) {
    None
  } else {
    let atMs = dueTime(frame, occurrence) +. event.durationMs
    if atMs > frame.atMs || frame.atMs -. atMs >= historyMs {
      None
    } else {
      Some({id: occurrence.id, eventId: event.id, atMs})
    }
  }
}

// Open scopes follow clock corrections. Freeze the time only when the scope closes.
let recentCompletions = frame => {
  let result = frame.closedCompletions->Array.copy
  frame.occurrences->Array.forEach(occurrence =>
    completion(frame, occurrence)->Option.forEach(item => result->Array.push(item))
  )
  let events = TimelinePlan.byId(frame.document)
  result->Array.map(({id, eventId, atMs}) =>
    switch events->Map.get(eventId) {
    | Some(event) => {
        id,
        eventId,
        name: event.name,
        audience: event.audience,
        age: frame.atMs -. atMs,
      }
    | None => JsError.throwWithMessage("Missing completed timeline event")
    }
  )
}
