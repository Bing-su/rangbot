type alert = SessionFrame.alert

let messageKey = (alert: alert) => alert.messageKey
let speechKey = (alert: alert) => alert.speechKey

type operation = SessionFrame.outputOperation =
  | @as("emitted") Emitted
  | @as("updated") Updated
  | @as("restored") Restored

@tag("kind")
type change = SessionFrame.alertChange =
  | @as("retract") Retract({id: string})
  | @as("upsert") Upsert({id: string, operation: operation, alert: alert})

type presentation = {announce: array<alert>, visible: array<alert>}

type severityOrder = {alarm: int, alert: int, info: int}

let severityOrder = {alarm: 0, alert: 1, info: 2}

let defaultDurationMs = 4000.0
let duration = (alert: alert) => alert.durationMs->Option.getOr(defaultDurationMs)
let remainingMs = (elapsedMs, alert) => duration(alert) -. (elapsedMs -. alert.dueMs)
let activeAt = (elapsedMs, alert) => remainingMs(elapsedMs, alert) > 0.0

let canDisplay = (alert: alert) => alert.display != Some(false)

let updateAnnouncement = (announcements, id, alert, operation) => {
  if (
    (operation == Emitted && canDisplay(alert)) ||
    Option.isSome(speechKey(alert)) ||
    Option.isSome(alert.sound)
  ) {
    announcements->Map.set(id, alert)
  } else {
    announcements
    ->Map.get(id)
    ->Option.forEach(queued => {
      // A silent correction can shorten the audio window, but cannot revive expired speech.
      let text = switch speechKey(queued) {
      | Some(key) if key == messageKey(queued) => Some(messageKey(alert))
      | text => text
      }
      // The engine also attaches fields outside the presentation contract.
      let durationMs = min(duration(queued), remainingMs(queued.dueMs, alert))
      let updated = {
        ...alert,
        dueMs: queued.dueMs,
        durationMs,
        speechKey: ?text,
        sound: ?queued.sound,
      }
      announcements->Map.set(id, updated)
    })
  }
}

let presentAlerts = (active: array<SessionFrame.alert>, changes) => {
  let announcements = Map.make()
  let visible = changes->Array.reduce(active, (visible, change) => {
    switch change {
    | Retract({id}) =>
      announcements->Map.delete(id)->ignore
      visible->Array.filter(alert => alert.SessionFrame.outputId != Some(id))
    | Upsert({id, alert, operation}) =>
      let visible = visible->Array.filter(alert => alert.SessionFrame.outputId != Some(id))
      let owned = {...alert, outputId: id}
      if canDisplay(owned) {
        visible->Array.push(owned)
      }
      updateAnnouncement(announcements, id, owned, operation)
      visible
    }
  })
  {announce: announcements->Map.values->Array.fromIterator, visible}
}

@val @scope("JSON") external encodeKey: array<string> => string = "stringify"
let ownerKey = (contentId, scope) => encodeKey(["content", contentId, scope])
let audioOwner = (alert: SessionFrame.alert) =>
  switch alert.SessionFrame.outputId {
  | Some(id) => Some(id)
  | None =>
    alert.SessionFrame.contentId->Option.map(contentId =>
      ownerKey(contentId, alert.SessionFrame.scope->Option.getOr("encounter"))
    )
  }

// Retractions include audio-only outputs that never entered the visible list.
let closeContent = (visible: array<alert>, contentIds, changes: array<change>) => {
  let owners = Set.make()
  changes->Array.forEach(change =>
    switch change {
    | Retract({id}) => owners->Set.add(id)
    | Upsert(_) => ()
    }
  )
  let retained = if contentIds->Array.length == 0 {
    visible
  } else {
    let closed = contentIds->Set.fromArray
    closed->Set.forEach(id => {
      owners->Set.add(ownerKey(id, "encounter"))
      owners->Set.add(ownerKey(id, "phase"))
    })
    visible->Array.filter(alert => {
      let removed =
        alert.scope != Some("territory") &&
          alert.contentId->Option.mapOr(false, id => closed->Set.has(id))
      if removed {
        alert.outputId->Option.forEach(id => owners->Set.add(id))
      }
      !removed
    })
  }
  (retained, owners)
}
