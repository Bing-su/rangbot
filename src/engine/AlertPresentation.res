type alert

@get external outputId: alert => option<string> = "outputId"
@get external display: alert => option<bool> = "display"
@get external dueMs: alert => float = "dueMs"
@get external messageKey: alert => string = "messageKey"
@get external speechKey: alert => option<string> = "speechKey"
@get external sound: alert => option<string> = "sound"

type owner = {outputId: string}
type audio = {dueMs: float, speechKey: option<string>, sound: option<string>}

// Keep the session's optional fields and payloads, including instructions and values.
@val @scope("Object") external copyWithOwner: (dict<unit>, alert, owner) => alert = "assign"
@val @scope("Object") external copyWithAudio: (dict<unit>, alert, audio) => alert = "assign"

type operation =
  | @as("emitted") Emitted
  | @as("updated") Updated
  | @as("restored") Restored

@tag("kind")
type change =
  | @as("upsert") Upsert({id: string, alert: alert, operation: operation})
  | @as("retract") Retract({id: string})

type presentation = {announce: array<alert>, visible: array<alert>}

type severityOrder = {alarm: int, alert: int, info: int}

let severityOrder = {alarm: 0, alert: 1, info: 2}

let canDisplay = alert =>
  switch display(alert) {
  | Some(false) => false
  | _ => true
  }

let updateAnnouncement = (announcements, id, alert, operation) => {
  if (
    (operation == Emitted && canDisplay(alert)) ||
    Option.isSome(speechKey(alert)) ||
    Option.isSome(sound(alert))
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
      let updated = copyWithAudio(
        Dict.make(),
        alert,
        {
          dueMs: dueMs(queued),
          speechKey: text,
          sound: sound(queued),
        },
      )
      announcements->Map.set(id, updated)
    })
  }
}

let presentAlerts = (active, changes) => {
  let announcements = Map.make()
  let visible = changes->Array.reduce(active, (visible, change) => {
    switch change {
    | Retract({id}) =>
      announcements->Map.delete(id)->ignore
      visible->Array.filter(alert => outputId(alert) != Some(id))
    | Upsert({id, alert, operation}) =>
      let visible = visible->Array.filter(alert => outputId(alert) != Some(id))
      let owned = copyWithOwner(Dict.make(), alert, {outputId: id})
      if canDisplay(owned) {
        visible->Array.push(owned)
      }
      updateAnnouncement(announcements, id, owned, operation)
      visible
    }
  })
  {announce: announcements->Map.values->Array.fromIterator, visible}
}
