type alert = SessionFrame.alert

let dueMs = (alert: alert) => alert.dueMs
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
      // Speak the latest text while keeping the first announcement's expiry and audio.
      let text = switch speechKey(queued) {
      | Some(key) if key == messageKey(queued) => Some(messageKey(alert))
      | text => text
      }
      // The engine also attaches fields outside the presentation contract.
      let updated = {...alert, dueMs: queued.dueMs, speechKey: ?text, sound: ?queued.sound}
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
